import SwiftUI
import Foundation

/// Runs shell commands through an interactive-login zsh so the app inherits the
/// user's real environment (ANDROID_HOME, JAVA_HOME, eas/adb/emulator on PATH),
/// exactly like a Terminal session — GUI apps otherwise get a bare PATH.
final class CommandRunner {
    private var process: Process?

    var isRunning: Bool { process?.isRunning ?? false }

    /// Stream a long-running command, delivering output lines as they arrive.
    func stream(_ command: String,
                onOutput: @escaping (String) -> Void,
                onFinish: @escaping (Int32) -> Void) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-l", "-i", "-c", command]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if !data.isEmpty, let s = String(data: data, encoding: .utf8) {
                DispatchQueue.main.async { onOutput(s) }
            }
        }
        p.terminationHandler = { proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async { onFinish(proc.terminationStatus) }
        }
        do { try p.run(); self.process = p }
        catch { DispatchQueue.main.async { onOutput("Failed to launch: \(error.localizedDescription)\n"); onFinish(-1) } }
    }

    /// Run a short command to completion and return its trimmed output.
    static func capture(_ command: String) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-l", "-i", "-c", command]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    func stop() { process?.terminate() }
}

struct StatusItem: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let ok: Bool
}

struct Worktree: Identifiable, Equatable {
    var id: String { appDir }
    let appDir: String   // the apps/midnight-mobile dir mm should use
    let label: String    // e.g. "main" or "feature-x"
    let path: String     // worktree root
}

struct EASBuild: Identifiable, Equatable {
    let id: String
    let profile: String
    let status: String       // FINISHED / IN_PROGRESS / ERRORED / …
    let version: String
    let created: String      // YYYY-MM-DD
    let url: String          // artifact download URL ("" if none)
    var installable: Bool { status == "FINISHED" && !url.isEmpty }
    var ext: String { url.contains(".aab") ? "aab" : "apk" }
}

enum TaskState: Equatable { case idle, running, success, failure }

/// Concise per-section result shown inline (the full output still streams to the console).
struct ActionStatus: Equatable {
    var state: TaskState = .idle
    var summary: String = ""
    var issues: [String] = []
}

@MainActor
final class AppModel: ObservableObject {
    @Published var log: String = "Welcome to Mobile Toolkit.\nPick an action from the sidebar — output appears here.\n\n"
    @Published var running = false
    /// Short description of the in-flight task, shown in the status strip.
    @Published var currentTask = ""
    /// Per-section outcome (keyed by section: dashboard/setup/emulator/develop/ship).
    @Published var results: [String: ActionStatus] = [:]
    @Published var status: [StatusItem] = []
    @Published var avds: [String] = []
    @Published var devices: [String] = []
    @Published var expoAccount: String = "—"
    @Published var projectPath: String = ""
    @Published var refreshing = false
    /// Human summary of any running emulator(s), e.g. "Pixel_10_Pro_XL (emulator-5554)".
    @Published var emulatorStatus: String = "not running"
    @Published var emulatorRunning: Bool = false
    /// Selected device serial that all device commands target; "" = auto (first connected).
    @Published var target: String = ""
    /// Recent EAS cloud builds (from `eas build:list --json`).
    @Published var builds: [EASBuild] = []
    @Published var loadingBuilds = false
    /// Git worktrees (main + linked); the chosen one's app dir is exported as MM_APP.
    @Published var worktrees: [Worktree] = []
    /// The app dir (worktree) all commands build/run from; "" = whatever the shell rc has.
    @Published var selectedAppDir: String = ""

    private let runner = CommandRunner()

    /// Path to the `mm` toolkit script. Bundled inside the .app (Contents/Resources)
    /// when distributed — so the app is fully self-contained and needs no separate
    /// install — falling back to a user-installed copy when running from source.
    let toolkit: String = AppModel.resolveToolkit()

    nonisolated static func resolveToolkit() -> String {
        if let p = Bundle.main.path(forResource: "midnight-mobile", ofType: "zsh") { return p }
        if let exe = Bundle.main.executableURL {
            let res = exe.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Resources/midnight-mobile.zsh")
            if FileManager.default.fileExists(atPath: res.path) { return res.path }
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".midnight-mobile.zsh").path
    }

    /// Export the selected worktree's MM_APP into a command (so builds/processes use it).
    private func appEnv() -> String {
        selectedAppDir.isEmpty ? "" : "export MM_APP=\(shq(selectedAppDir)); "
    }

    static func isEmulator(_ serial: String) -> Bool { serial.hasPrefix("emulator-") }

    /// Label a serial as a phone or emulator for the UI.
    static func deviceLabel(_ serial: String) -> String {
        isEmulator(serial) ? "🤖 \(serial)" : "📱 \(serial)"
    }

    /// Shell prefix that pins (or clears) ANDROID_SERIAL so mm's _mm_device targets the chosen device.
    private func targetEnv() -> String {
        target.isEmpty ? "unset ANDROID_SERIAL; " : "export ANDROID_SERIAL=\(shq(target)); "
    }

    /// Build a device-scoped command: pin worktree + target, source the toolkit, run `inner`.
    private func deviceCmd(_ inner: String) -> String {
        "\(appEnv())\(targetEnv())source \(shq(toolkit)); \(inner)"
    }

    /// Build a worktree-scoped (non-device) command.
    private func appCmd(_ inner: String) -> String {
        "\(appEnv())source \(shq(toolkit)); \(inner)"
    }

    // MARK: output — buffered so chatty builds don't thrash the UI

    private var logBuffer = ""
    private var flushScheduled = false

    /// Accumulate output and flush to the published `log` at most ~10×/sec, so a
    /// fast-printing build triggers one re-render per tick instead of per chunk.
    func appendLog(_ s: String) {
        logBuffer += s
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.flushLog() }
    }

    private func flushLog() {
        flushScheduled = false
        guard !logBuffer.isEmpty else { return }
        var combined = log + logBuffer
        logBuffer = ""
        // keep the console bounded — rendering a giant string is what makes it lag
        let cap = 40_000
        if combined.count > cap { combined = "…(earlier output trimmed)…\n" + String(combined.suffix(cap)) }
        log = combined
    }

    func clearLog() { logBuffer = ""; log = "" }

    private func banner(_ title: String) {
        appendLog("\n\u{001B}» \(title)\n" + String(repeating: "─", count: 56) + "\n")
    }

    private var activeKey = ""
    private var activeOutput = ""
    private var userStopped = false

    /// Run a command, streaming output into the console (never blocks the UI).
    /// `key` is the section that owns the inline result banner.
    func run(_ command: String, title: String, key: String) {
        guard !running else { appendLog("\n[busy — stop the current task first]\n"); flushLog(); return }
        banner(title)
        running = true
        currentTask = title
        activeKey = key
        activeOutput = ""
        userStopped = false
        results[key] = ActionStatus(state: .running, summary: title)
        runner.stream(command, onOutput: { [weak self] out in
            guard let self else { return }
            self.appendLog(out)
            self.activeOutput += out
            if self.activeOutput.count > 24_000 { self.activeOutput = String(self.activeOutput.suffix(24_000)) }
        }, onFinish: { [weak self] code in
            guard let self else { return }
            self.appendLog("\n[finished, exit \(code)]\n")
            self.flushLog()
            self.finish(key: key, code: code)
            self.running = false
            self.currentTask = ""
            self.refresh()
        })
    }

    private func finish(key: String, code: Int32) {
        let issues = Self.extractIssues(activeOutput)
        if userStopped {
            results[key] = ActionStatus(state: .success, summary: "Stopped")
        } else if code != 0 {
            results[key] = ActionStatus(state: .failure,
                                        summary: "Failed (exit \(code))",
                                        issues: issues.isEmpty ? [Self.tailLine(activeOutput)] : issues)
        } else if !issues.isEmpty {
            results[key] = ActionStatus(state: .failure,
                                        summary: "\(issues.count) issue\(issues.count == 1 ? "" : "s") to resolve",
                                        issues: issues)
        } else {
            results[key] = ActionStatus(state: .success, summary: Self.tailLine(activeOutput))
        }
    }

    func stop() { userStopped = true; runner.stop(); appendLog("\n[stopped]\n"); flushLog(); running = false; currentTask = "" }

    /// Pull out the lines that look like problems, so a section can show them inline.
    static func extractIssues(_ s: String) -> [String] {
        let markers = ["✗", "MISSING", "not found", "CommandError", "error:", "Error:", "FAILS",
                       "No AVDs", "Not a file", "Unable to", "not connected", "not installed",
                       "still failing", "Could not", "denied", "No system images"]
        var out: [String] = []
        for raw in s.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("[finished") || line.hasPrefix("▸") { continue }
            if markers.contains(where: { line.localizedCaseInsensitiveContains($0) }) {
                if !out.contains(line) { out.append(line) }
            }
            if out.count >= 6 { break }
        }
        return out
    }

    static func tailLine(_ s: String) -> String {
        let lines = s.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("[finished") }
        return lines.last ?? "Done"
    }

    /// Parse `git worktree list` output into Worktree models.
    nonisolated static func parseWorktrees(_ raw: String) -> [Worktree] {
        var out: [Worktree] = []
        for line in raw.split(separator: "\n") {
            let s = String(line)
            guard let root = s.split(separator: " ", omittingEmptySubsequences: true).first.map(String.init),
                  !root.isEmpty else { continue }
            var label = "detached"
            if let b = s.firstIndex(of: "["), let e = s.lastIndex(of: "]"), b < e {
                label = String(s[s.index(after: b)..<e])
            }
            let candidate = root + "/apps/midnight-mobile"
            let appDir = FileManager.default.fileExists(atPath: candidate) ? candidate : root
            out.append(Worktree(appDir: appDir, label: label, path: root))
        }
        return out
    }

    /// Branch label of the currently selected worktree.
    var currentWorktreeLabel: String {
        if let w = worktrees.first(where: { $0.appDir == selectedAppDir }) { return w.label }
        return selectedAppDir.isEmpty ? "default" : "custom path"
    }

    // MARK: status

    func refresh() {
        refreshing = true
        let tk = toolkit
        DispatchQueue.global().async { [weak self] in
            let src = "source \(shq(tk)) 2>/dev/null; "
            let devicesRaw = CommandRunner.capture("adb devices 2>/dev/null | awk 'NR>1 && $2==\"device\"{print $1}'")
            let avdsRaw = CommandRunner.capture("emulator -list-avds 2>/dev/null")
            let expo = CommandRunner.capture("command -v eas >/dev/null && eas whoami 2>/dev/null | head -1")
            let proj = CommandRunner.capture(src + "print -r -- \"$MM_APP\"")
            let adbOk = CommandRunner.capture("command -v adb >/dev/null && echo y")
            let easOk = CommandRunner.capture("command -v eas >/dev/null && echo y")
            let nodeOk = CommandRunner.capture("command -v node >/dev/null && echo y")
            let javaOk = CommandRunner.capture("/usr/libexec/java_home -v 17 >/dev/null 2>&1 && echo y")
            let avdmOk = CommandRunner.capture("command -v avdmanager >/dev/null 2>&1 || ls \"${ANDROID_HOME:-$HOME/Library/Android/sdk}\"/cmdline-tools/latest/bin/avdmanager >/dev/null 2>&1; [ $? -eq 0 ] && echo y")
            let wtRaw = CommandRunner.capture(src + "root=$(git -C \"$MM_APP\" rev-parse --show-toplevel 2>/dev/null); [ -n \"$root\" ] && git -C \"$root\" worktree list 2>/dev/null")
            let wts = AppModel.parseWorktrees(wtRaw)
            let emuRaw = CommandRunner.capture("for d in $(adb devices 2>/dev/null | awk '/^emulator-/{print $1}'); do n=$(adb -s $d emu avd name 2>/dev/null | head -1 | tr -d '\\r'); echo \"${n:-$d} ($d)\"; done")
            DispatchQueue.main.async {
                let devs = devicesRaw.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                self?.devices = devs
                self?.avds = avdsRaw.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                self?.expoAccount = expo.isEmpty ? "not logged in" : expo
                if !proj.isEmpty { self?.projectPath = proj }
                self?.worktrees = wts
                let emus = emuRaw.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                self?.emulatorRunning = !emus.isEmpty
                self?.emulatorStatus = emus.isEmpty ? "not running" : emus.joined(separator: ", ")
                // default the worktree selection to the active project dir
                if (self?.selectedAppDir.isEmpty ?? true), !proj.isEmpty { self?.selectedAppDir = proj }
                // drop the pinned target if that device is no longer connected
                if let t = self?.target, !t.isEmpty, !devs.contains(t) { self?.target = "" }
                let dev = devs
                let tname = self?.targetName ?? "auto"
                self?.status = [
                    StatusItem(label: "Active target", value: tname, ok: !dev.isEmpty),
                    StatusItem(label: "Emulator", value: emus.isEmpty ? "not running" : emus.joined(separator: ", "), ok: !emus.isEmpty),
                    StatusItem(label: "Worktree / branch", value: self?.currentWorktreeLabel ?? "—", ok: true),
                    StatusItem(label: "Device / emulator", value: dev.isEmpty ? "none connected" : dev.joined(separator: ", "), ok: !dev.isEmpty),
                    StatusItem(label: "Expo account", value: expo.isEmpty ? "not logged in" : expo, ok: !expo.isEmpty),
                    StatusItem(label: "adb", value: adbOk == "y" ? "found" : "missing", ok: adbOk == "y"),
                    StatusItem(label: "eas-cli", value: easOk == "y" ? "found" : "missing", ok: easOk == "y"),
                    StatusItem(label: "node", value: nodeOk == "y" ? "found" : "missing", ok: nodeOk == "y"),
                    StatusItem(label: "JDK 17", value: javaOk == "y" ? "found" : "missing", ok: javaOk == "y"),
                    StatusItem(label: "cmdline-tools (avd)", value: avdmOk == "y" ? "found" : "missing", ok: avdmOk == "y"),
                ]
                self?.refreshing = false
            }
        }
    }

    // MARK: actions

    func doctor() { run(appCmd("mm doctor"), title: "Health check (mm doctor)", key: "dashboard") }

    func startEmulator(_ avd: String) {
        run("emulator -avd \(shq(avd)) >/tmp/mm-emulator.log 2>&1 & disown; echo 'Emulator \(avd) launching (logs → /tmp/mm-emulator.log). Give it ~30s to boot.'",
            title: "Start emulator: \(avd)", key: "emulator")
    }

    /// Kill any running emulator(s) — e.g. when you switch to developing on a phone.
    func stopEmulator() {
        run("running=$(adb devices | awk '/^emulator-/{print $1}'); if [ -z \"$running\" ]; then echo 'No emulator is running.'; else for d in $running; do adb -s \"$d\" emu kill 2>/dev/null && echo \"Stopped $d\"; done; fi",
            title: "Stop running emulator(s)", key: "emulator")
    }

    /// Force-stop the installed app on the current target. On a phone you can't
    /// "kill the device" — this closes the app; pair with Kill Metro to fully stop.
    func stopApp() {
        run(deviceCmd("s=$(_mm_device) || exit 1; pkg=$(_mm_installed_pkg \"$s\"); if [ -z \"$pkg\" ]; then echo \"No midnight app installed on $s.\"; else adb -s \"$s\" shell am force-stop \"$pkg\" && echo \"Force-stopped $pkg on $s — the app is closed; the device stays on.\"; fi"),
            title: "Stop app on \(targetName)", key: "develop")
    }

    func killMetro() { run(appCmd("mm metro-kill"), title: "Kill Metro (port 8081)", key: "develop") }

    /// Create a new git worktree under Claude Code's location (.claude/worktrees/<name>) and switch to it.
    func addWorktree(name: String, branch: String) {
        let safe = name.replacingOccurrences(of: " ", with: "-")
        let b = branch.isEmpty ? "" : " -b \(shq(branch))"
        run("root=$(git -C \(shq(selectedAppDir.isEmpty ? projectPath : selectedAppDir)) rev-parse --show-toplevel 2>/dev/null); [ -z \"$root\" ] && { echo 'Not a git repo'; exit 1; }; dir=\"$root/.claude/worktrees/\(safe)\"; git -C \"$root\" worktree add \"$dir\"\(b) && echo \"Created worktree at $dir\"",
            title: "Add worktree .claude/worktrees/\(safe)", key: "setup")
    }

    func factoryReset(_ avd: String) {
        run("for d in $(adb devices | awk '/^emulator-/{print $1}'); do adb -s \"$d\" emu kill 2>/dev/null; done; sleep 3; emulator -avd \(shq(avd)) -wipe-data -no-snapshot-load >/tmp/mm-emulator.log 2>&1 & disown; echo 'Factory-resetting \(avd) (wipe + cold boot). Logs → /tmp/mm-emulator.log.'",
            title: "Factory-reset emulator: \(avd)", key: "emulator")
    }

    func devBuildRun() {
        run(deviceCmd("mm dev run"), title: "Develop on \(targetName): build + install dev client + Metro", key: "develop")
    }

    func startMetro() {
        run(deviceCmd("mm dev start"), title: "Start Metro dev server", key: "develop")
    }

    func installAPK(_ path: String) {
        run(deviceCmd("mm install \(shq(path))"), title: "Install \(path) on \(targetName)", key: "develop")
    }

    /// Human-readable name of the active target.
    var targetName: String { target.isEmpty ? "auto (first connected)" : target }

    func login() { run(appCmd("mm whoami"), title: "Expo account (use Login in Terminal to sign in)", key: "ship") }

    /// Open Terminal running a bundled-toolkit command — for interactive flows that need
    /// a TTY / password (mm setup installs, eas login). Writes a .command and opens it.
    func runInTerminal(_ mmCommand: String, label: String) {
        let body = "#!/bin/zsh\nsource \(shq(toolkit))\n\(mmCommand)\necho\necho '— done. You can close this window. —'\n"
        let path = NSTemporaryDirectory() + "mm-\(label).command"
        try? body.write(toFile: path, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-a", "Terminal", path]
        try? p.run()
    }

    /// Guided dependency installer (interactive — opens Terminal so it can prompt + sudo).
    func installDeps() { runInTerminal("mm setup", label: "setup"); appendLog("\n▸ Opened the guided installer in Terminal (mm setup). Answer the prompts there; it can install Homebrew/JDK/SDK/etc.\n"); flushLog() }

    /// Interactive Expo login in Terminal.
    func loginInTerminal() { runInTerminal("mm login", label: "login"); appendLog("\n▸ Opened Expo login in Terminal (mm login). Sign in there, then come back.\n"); flushLog() }

    func easBuild(_ profile: String) {
        run(appCmd("mm build eas \(shq(profile))"), title: "EAS cloud build: \(profile)", key: "ship")
    }

    func ota(_ message: String) {
        run(appCmd("mm ota \(shq(message))"), title: "Publish OTA update", key: "ship")
    }

    // MARK: builds

    /// Build a profile locally on this Mac and save the artifact to /tmp/mm-<profile>.{apk,aab}.
    func localBuild(_ profile: String) {
        run(appCmd("mm build local \(shq(profile))"), title: "Local build (\(profile)) → /tmp", key: "builds")
    }

    /// Install any saved artifact (a local build or a downloaded EAS build) on the target.
    func installSavedBuild(_ path: String) {
        run(deviceCmd("mm install \(shq(path))"), title: "Install \(path) on \(targetName)", key: "builds")
    }

    /// Fetch the list of recent EAS cloud builds for this project.
    func loadBuilds() {
        loadingBuilds = true
        let cmd = "\(appEnv())cd \"$MM_APP\" 2>/dev/null && eas build:list --platform android --limit 20 --non-interactive --json 2>/dev/null"
        DispatchQueue.global().async { [weak self] in
            let json = CommandRunner.capture(cmd)
            let parsed = AppModel.parseBuilds(json)
            DispatchQueue.main.async { self?.builds = parsed; self?.loadingBuilds = false }
        }
    }

    nonisolated static func parseBuilds(_ json: String) -> [EASBuild] {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.map { obj in
            let arts = obj["artifacts"] as? [String: Any]
            let created = (obj["createdAt"] as? String).map { String($0.prefix(10)) } ?? ""
            return EASBuild(
                id: obj["id"] as? String ?? UUID().uuidString,
                profile: obj["buildProfile"] as? String ?? "—",
                status: obj["status"] as? String ?? "—",
                version: obj["appVersion"] as? String ?? "",
                created: created,
                url: (arts?["applicationArchiveUrl"] as? String) ?? ""
            )
        }
    }

    /// Download an EAS build artifact to /tmp and install it on the target.
    func downloadAndInstall(_ b: EASBuild) {
        guard b.installable else { run("echo 'This build has no downloadable artifact (status: \(b.status)).'", title: "Build not installable", key: "builds"); return }
        let out = "/tmp/mm-\(b.profile)-\(b.id.prefix(8)).\(b.ext)"
        run(deviceCmd("echo 'Downloading \(b.profile) build…'; curl -fL -o \(shq(out)) \(shq(b.url)) && echo 'Saved \(out)' && mm install \(shq(out))"),
            title: "Download + install \(b.profile) on \(targetName)", key: "builds")
    }

    func logs() { run(deviceCmd("mm logs"), title: "Tail logs on \(targetName) (Stop to end)", key: "develop") }

    func setup() { run(appCmd("printf 'n\\nn\\nn\\nn\\nn\\nn\\nn\\n' | mm setup"), title: "Dependency check (read-only)", key: "setup") }

    func addAVD(name: String, device: String, image: String) {
        let avdm = "\"$({ command -v avdmanager || echo \"${ANDROID_HOME:-$HOME/Library/Android/sdk}/cmdline-tools/latest/bin/avdmanager\"; } | head -1)\""
        run("echo no | \(avdm) create avd -n \(shq(name)) -k \(shq(image)) -d \(shq(device)) --force && echo 'Created \(name) ✓'",
            title: "Add device model: \(name)", key: "emulator")
    }

    /// nonisolated + static so the Add-AVD sheet can load these off the main thread
    /// (they shell out and would otherwise freeze the window while it opens).
    nonisolated static func systemImages() -> [String] {
        let raw = CommandRunner.capture("ah=\"${ANDROID_HOME:-$HOME/Library/Android/sdk}\"; cd \"$ah/system-images\" 2>/dev/null && for d in */*/*; do [ -d \"$d\" ] && echo \"system-images;$(echo \"$d\" | tr '/' ';')\"; done")
        return raw.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    nonisolated static func deviceProfiles() -> [String] {
        let avdmFind = "{ command -v avdmanager || echo \"${ANDROID_HOME:-$HOME/Library/Android/sdk}/cmdline-tools/latest/bin/avdmanager\"; } | head -1"
        let raw = CommandRunner.capture("avdm=$(\(avdmFind)); \"$avdm\" list device 2>/dev/null | grep 'id:' | sed -E 's/.*\"([^\"]+)\".*/\\1/'")
        return raw.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    func setProjectPath(_ path: String) {
        run(appCmd("mm path \(shq(path))"), title: "Set project folder", key: "setup")
    }

    func openToolkitInTerminal() {
        _ = CommandRunner.capture("open -a Terminal")
    }
}

/// shell-quote a string for safe interpolation into a zsh -c command.
func shq(_ s: String) -> String {
    "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}
