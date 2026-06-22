import SwiftUI
import AppKit

// MARK: - Shared components

struct PaneHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 22, weight: .bold))
            Text(subtitle).font(.system(size: 12)).foregroundColor(Theme.textDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Card<Content: View>: View {
    let title: String?
    @ViewBuilder var content: () -> Content
    init(_ title: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.content = content
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(.white.opacity(0.85)) }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }
}

struct ActionButton: View {
    let title: String
    let icon: String
    var kind: Kind = .secondary
    var disabled: Bool = false
    let action: () -> Void
    enum Kind { case primary, secondary, danger }
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(title).font(.system(size: 12.5, weight: .semibold))
            }
            .padding(.vertical, 9).padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .background(background)
            .foregroundColor(foreground)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(stroke, lineWidth: 1))
            .opacity(disabled ? 0.4 : 1)
            .scaleEffect(hover && !disabled ? 1.015 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hover = $0 }
    }
    @ViewBuilder private var background: some View {
        switch kind {
        case .primary: Theme.headerGradient
        case .secondary: Theme.panel2
        case .danger: Theme.bad.opacity(0.18)
        }
    }
    private var foreground: Color { kind == .primary ? .white : (kind == .danger ? Theme.bad : .white.opacity(0.9)) }
    private var stroke: Color { kind == .secondary ? Color.white.opacity(0.08) : Color.clear }
}

/// Inline status/result for a section: running spinner, green success, or red issues list.
struct ResultBanner: View {
    @EnvironmentObject var model: AppModel
    let key: String
    var body: some View {
        if let r = model.results[key], r.state != .idle {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 9) {
                    switch r.state {
                    case .running:
                        ProgressView().controlSize(.small).scaleEffect(0.75)
                        Text(r.summary.isEmpty ? "Working…" : r.summary).font(.system(size: 12, weight: .semibold))
                    case .success:
                        Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.good)
                        Text("Success").font(.system(size: 12, weight: .semibold))
                        Text(r.summary).font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(1)
                    case .failure:
                        Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Theme.bad)
                        Text(r.summary).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.bad)
                    case .idle: EmptyView()
                    }
                    Spacer()
                }
                if !r.issues.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(r.issues.prefix(6), id: \.self) { issue in
                            HStack(alignment: .top, spacing: 6) {
                                Text("•").foregroundColor(Theme.bad)
                                Text(issue).font(.system(size: 11, design: .monospaced)).foregroundColor(.white.opacity(0.8))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Text("Full output in the console below.").font(.system(size: 10)).foregroundColor(Theme.textDim).padding(.top, 2)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 11).fill(bg(r.state)))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(border(r.state), lineWidth: 1))
        }
    }
    private func bg(_ s: TaskState) -> Color {
        switch s { case .success: return Theme.good.opacity(0.10); case .failure: return Theme.bad.opacity(0.10); default: return Theme.panel2 }
    }
    private func border(_ s: TaskState) -> Color {
        switch s { case .success: return Theme.good.opacity(0.4); case .failure: return Theme.bad.opacity(0.4); default: return Color.white.opacity(0.1) }
    }
}

// MARK: - Detail switch

struct DetailPane: View {
    let section: Section
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch section {
                case .dashboard: DashboardPane()
                case .emulator: EmulatorPane()
                case .develop: DevelopPane()
                case .builds: BuildsPane()
                case .ship: ShipPane()
                case .setup: SetupPane()
                }
            }
            .padding(24)
        }
    }
}

// MARK: - Dashboard

struct DashboardPane: View {
    @EnvironmentObject var model: AppModel
    let cols = [GridItem(.adaptive(minimum: 220), spacing: 12)]
    var body: some View {
        PaneHeader(title: "Dashboard", subtitle: "Everything the toolkit needs, at a glance")
        HStack {
            ActionButton(title: "Refresh status", icon: "arrow.clockwise", kind: .primary) { model.refresh() }
                .frame(width: 170)
            ActionButton(title: "Run health check", icon: "stethoscope", disabled: model.running) { model.doctor() }
                .frame(width: 190)
            Spacer()
        }
        ResultBanner(key: "dashboard")
        LazyVGrid(columns: cols, spacing: 12) {
            ForEach(model.status) { item in
                Card {
                    HStack(spacing: 10) {
                        Circle().fill(item.ok ? Theme.good : Theme.bad).frame(width: 9, height: 9)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label).font(.system(size: 12, weight: .semibold))
                            Text(item.value).font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(2)
                        }
                        Spacer()
                    }
                }
            }
        }
        if model.status.isEmpty {
            Text("Press “Refresh status”.").font(.system(size: 12)).foregroundColor(Theme.textDim)
        }
    }
}

// MARK: - Emulator

struct EmulatorPane: View {
    @EnvironmentObject var model: AppModel
    @State private var selected = ""
    @State private var showAdd = false

    var body: some View {
        PaneHeader(title: "Emulator", subtitle: "Start, factory-reset, or add Android device models")
        ResultBanner(key: "emulator")
        Card("Status") {
            HStack(spacing: 9) {
                Circle().fill(model.emulatorRunning ? Theme.good : Color.white.opacity(0.3)).frame(width: 9, height: 9)
                Text(model.emulatorRunning ? "Running: \(model.emulatorStatus)" : "No emulator running")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                ActionButton(title: "Stop emulator", icon: "stop.circle.fill", kind: .danger, disabled: !model.emulatorRunning || model.running) {
                    model.stopEmulator()
                }.frame(width: 160)
            }
            Text("Stop the emulator when you switch to developing on a physical phone (frees memory/CPU).")
                .font(.system(size: 11)).foregroundColor(Theme.textDim)
        }
        Card("Run an emulator") {
            if model.avds.isEmpty {
                Text("No AVDs found. Add one below, or install a system image via Setup.")
                    .font(.system(size: 12)).foregroundColor(Theme.textDim)
            } else {
                Picker("Device model", selection: $selected) {
                    ForEach(model.avds, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().frame(maxWidth: 360)
                HStack(spacing: 10) {
                    ActionButton(title: "Start emulator", icon: "play.fill", kind: .primary) {
                        model.startEmulator(curr)
                    }.frame(width: 170)
                    ActionButton(title: "Factory reset", icon: "arrow.counterclockwise", kind: .danger) {
                        model.factoryReset(curr)
                    }.frame(width: 160)
                }
            }
        }
        Card("Add a device model") {
            Text("Create a new AVD (Pixel, etc.) to test more screen sizes / API levels. Needs cmdline-tools + a system image.")
                .font(.system(size: 11.5)).foregroundColor(Theme.textDim)
            ActionButton(title: "Add device model…", icon: "plus.circle.fill") { showAdd = true }
                .frame(width: 200)
        }
        .sheet(isPresented: $showAdd) { AddAVDSheet() }
        .onAppear { if selected.isEmpty { selected = model.avds.first ?? "" } }
    }
    private var curr: String { selected.isEmpty ? (model.avds.first ?? "") : selected }
}

struct AddAVDSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @State private var images: [String] = []
    @State private var devices: [String] = []
    @State private var image = ""
    @State private var device = "pixel_8"
    @State private var name = ""
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add a device model").font(.system(size: 16, weight: .bold))
            if loading {
                HStack { ProgressView().controlSize(.small); Text("Loading system images & devices…").font(.system(size: 12)).foregroundColor(Theme.textDim) }
            } else if images.isEmpty {
                Text("No system images installed. Open Android Studio → SDK Manager and install a system image, then retry.")
                    .font(.system(size: 12)).foregroundColor(Theme.bad)
            } else {
                field("Name") { TextField("e.g. Pixel_8_API37", text: $name).textFieldStyle(.roundedBorder) }
                field("Device profile") {
                    Picker("", selection: $device) { ForEach(devices, id: \.self) { Text($0).tag($0) } }.labelsHidden()
                }
                field("System image") {
                    Picker("", selection: $image) { ForEach(images, id: \.self) { Text($0).tag($0) } }.labelsHidden()
                }
            }
            HStack {
                Spacer()
                ActionButton(title: "Cancel", icon: "xmark") { dismiss() }.frame(width: 110)
                ActionButton(title: "Create", icon: "checkmark", kind: .primary, disabled: images.isEmpty || name.isEmpty) {
                    model.addAVD(name: name, device: device, image: image); dismiss()
                }.frame(width: 120)
            }
        }
        .padding(22).frame(width: 460)
        .background(Theme.panel)
        .task {
            // load off the main thread so the sheet opens instantly
            let imgs = await Task.detached { AppModel.systemImages() }.value
            let devs = await Task.detached { AppModel.deviceProfiles() }.value
            images = imgs
            devices = devs
            image = imgs.first ?? ""
            if devs.contains("pixel_8") { device = "pixel_8" } else { device = devs.first ?? "" }
            loading = false
        }
    }
    @ViewBuilder private func field<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.textDim)
            c()
        }
    }
}

// MARK: - Develop

struct DevelopPane: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        PaneHeader(title: "Develop", subtitle: "Build, run, and inspect on the connected device")
        ResultBanner(key: "develop")
        Card("Target") {
            HStack(spacing: 8) {
                Image(systemName: model.devices.isEmpty ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundColor(model.devices.isEmpty ? Theme.bad : Theme.good)
                Text(model.devices.isEmpty ? "No device — start an emulator or plug in a phone" : "Acting on \(model.targetName)")
                    .font(.system(size: 12))
                Spacer()
                ActionButton(title: "Refresh", icon: "arrow.clockwise") { model.refresh() }.frame(width: 110)
            }
            Text("Switch between a connected phone and the emulator using the Target picker at the top — every action follows it.")
                .font(.system(size: 11)).foregroundColor(Theme.textDim)
        }
        Card("Run") {
            HStack(spacing: 10) {
                ActionButton(title: "Build & Run dev client", icon: "hammer.fill", kind: .primary, disabled: model.running || model.devices.isEmpty) { model.devBuildRun() }
                ActionButton(title: "Start Metro only", icon: "bolt.fill", disabled: model.running) { model.startMetro() }
            }
            HStack(spacing: 10) {
                ActionButton(title: "Install .apk / .aab…", icon: "shippingbox.fill", disabled: model.devices.isEmpty) { pickAndInstall() }
                ActionButton(title: "Tail logs", icon: "text.alignleft", disabled: model.devices.isEmpty) { model.logs() }
            }
            Text("“Build & Run” compiles the .dev client, installs it, and starts Metro for hot reload (first build takes a few minutes).")
                .font(.system(size: 11)).foregroundColor(Theme.textDim)
        }
        Card("Stop") {
            HStack(spacing: 10) {
                ActionButton(title: "Stop app on device", icon: "stop.fill", kind: .danger, disabled: model.devices.isEmpty) { model.stopApp() }
                ActionButton(title: "Kill Metro", icon: "bolt.slash.fill", kind: .danger) { model.killMetro() }
            }
            Text("On a phone you can't “turn it off” from here — you stop the app (force-stop) and/or Metro. To stop the emulator instead, use the Emulator tab. To move work to the phone, switch the Target picker at the top.")
                .font(.system(size: 11)).foregroundColor(Theme.textDim)
        }
    }
    private func pickAndInstall() {
        let p = NSOpenPanel()
        p.allowedContentTypes = []
        p.allowsMultipleSelection = false
        p.canChooseFiles = true
        if p.runModal() == .OK, let url = p.url { model.installAPK(url.path) }
    }
}

// MARK: - Builds

struct BuildsPane: View {
    @EnvironmentObject var model: AppModel
    @State private var localProfile = "preview"
    let profiles = ["development", "preview", "production"]

    var body: some View {
        PaneHeader(title: "Builds", subtitle: "Build locally, or download EAS cloud builds and install them")
        ResultBanner(key: "builds")

        Card("Build locally") {
            Text("Runs an EAS build on this Mac and saves the artifact to /tmp/mm-<profile>.apk (or .aab for production). ~15–25 min; needs JDK 17 + Android SDK.")
                .font(.system(size: 11.5)).foregroundColor(Theme.textDim)
            HStack(spacing: 12) {
                Picker("Profile", selection: $localProfile) { ForEach(profiles, id: \.self) { Text($0).tag($0) } }
                    .labelsHidden().frame(width: 200)
                ActionButton(title: "Build \(localProfile) locally", icon: "hammer.fill", kind: .primary, disabled: model.running) {
                    model.localBuild(localProfile)
                }.frame(width: 220)
                Spacer()
            }
            ActionButton(title: "Install a saved build…", icon: "square.and.arrow.down.fill", disabled: model.devices.isEmpty) { pickAndInstall() }
                .frame(width: 210)
        }

        Card("EAS cloud builds") {
            HStack {
                Text("Recent Android builds for this project")
                    .font(.system(size: 11.5)).foregroundColor(Theme.textDim)
                Spacer()
                if model.loadingBuilds { ProgressView().controlSize(.small).scaleEffect(0.7) }
                ActionButton(title: "Refresh", icon: "arrow.clockwise") { model.loadBuilds() }.frame(width: 110)
            }
            if model.builds.isEmpty && !model.loadingBuilds {
                Text("No builds loaded. Press Refresh (you must be logged in to Expo — see Ship).")
                    .font(.system(size: 11)).foregroundColor(Theme.textDim)
            }
            ForEach(model.builds) { b in BuildRow(build: b) }
        }
        .onAppear { if model.builds.isEmpty { model.loadBuilds() } }
    }
    private func pickAndInstall() {
        let p = NSOpenPanel()
        p.canChooseFiles = true; p.canChooseDirectories = false; p.allowsMultipleSelection = false
        p.directoryURL = URL(fileURLWithPath: "/tmp")
        if p.runModal() == .OK, let url = p.url { model.installSavedBuild(url.path) }
    }
}

struct BuildRow: View {
    @EnvironmentObject var model: AppModel
    let build: EASBuild
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(statusColor).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(build.profile).font(.system(size: 12, weight: .semibold))
                    if !build.version.isEmpty { Text("v\(build.version)").font(.system(size: 11)).foregroundColor(Theme.textDim) }
                }
                Text("\(build.status.lowercased()) · \(build.created)").font(.system(size: 10)).foregroundColor(Theme.textDim)
            }
            Spacer()
            ActionButton(title: "Download & Install", icon: "arrow.down.circle.fill", kind: .primary,
                         disabled: !build.installable || model.devices.isEmpty || model.running) {
                model.downloadAndInstall(build)
            }.frame(width: 190)
        }
        .padding(.vertical, 7).padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.panel2.opacity(0.5)))
    }
    private var statusColor: Color {
        switch build.status {
        case "FINISHED": return Theme.good
        case "IN_PROGRESS", "IN_QUEUE", "NEW": return Theme.accent2
        default: return Theme.bad
        }
    }
}

// MARK: - Ship

struct ShipPane: View {
    @EnvironmentObject var model: AppModel
    @State private var profile = "preview"
    @State private var otaMessage = ""
    let profiles = ["preview", "development", "production"]

    var body: some View {
        PaneHeader(title: "Ship", subtitle: "Expo cloud builds and over-the-air updates")
        ResultBanner(key: "ship")
        Card("Expo account") {
            HStack(spacing: 8) {
                Image(systemName: model.expoAccount == "not logged in" ? "person.crop.circle.badge.xmark" : "person.crop.circle.fill.badge.checkmark")
                    .foregroundColor(model.expoAccount == "not logged in" ? Theme.bad : Theme.good)
                Text(model.expoAccount).font(.system(size: 12))
                Spacer()
                ActionButton(title: "Log in to Expo…", icon: "person.crop.circle.badge.plus", kind: .primary) { model.loginInTerminal() }
                    .frame(width: 170)
                ActionButton(title: "Check", icon: "arrow.clockwise") { model.login() }.frame(width: 110)
            }
            Text("“Log in” opens Terminal (mm login) to sign into your Expo account. After connecting, cloud builds and OTA work here.")
                .font(.system(size: 11)).foregroundColor(Theme.textDim)
        }
        Card("Cloud build (EAS)") {
            Picker("Profile", selection: $profile) { ForEach(profiles, id: \.self) { Text($0).tag($0) } }
                .labelsHidden().frame(maxWidth: 220)
            ActionButton(title: "Build on EAS cloud", icon: "cloud.fill", kind: .primary, disabled: model.running) { model.easBuild(profile) }
                .frame(width: 210)
        }
        Card("Publish OTA update (preview)") {
            TextField("Update message", text: $otaMessage).textFieldStyle(.roundedBorder).frame(maxWidth: 400)
            ActionButton(title: "Publish OTA", icon: "paperplane.fill", kind: .primary, disabled: model.running) { model.ota(otaMessage.isEmpty ? "Manual OTA" : otaMessage) }
                .frame(width: 170)
        }
    }
}

// MARK: - Setup

struct SetupPane: View {
    @EnvironmentObject var model: AppModel
    @State private var path = ""
    @State private var showAddWT = false
    var body: some View {
        PaneHeader(title: "Setup", subtitle: "Dependencies and project location")
        ResultBanner(key: "setup")
        Card("Dependencies") {
            Text("Everything the app needs: Homebrew, fzf, node, JDK 17, eas-cli, Android SDK + emulator, cmdline-tools, and your Expo login. “Install everything” opens a guided installer in Terminal that sets it all up (it asks before each step and can prompt for your password). “Check” just reports what's present.")
                .font(.system(size: 11.5)).foregroundColor(Theme.textDim)
            HStack(spacing: 10) {
                ActionButton(title: "Install everything…", icon: "wand.and.stars", kind: .primary) { model.installDeps() }.frame(width: 200)
                ActionButton(title: "Check dependencies", icon: "checklist", disabled: model.running) { model.setup() }.frame(width: 190)
            }
        }
        Card("Project & worktree") {
            Text("Where mm builds & runs from. Pick any folder (repo root or app dir, in any location), or switch between git worktrees with the Worktree picker at the top.")
                .font(.system(size: 11.5)).foregroundColor(Theme.textDim)
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch").foregroundColor(Theme.accent2).font(.system(size: 11))
                Text(model.currentWorktreeLabel).font(.system(size: 11, weight: .semibold))
                Text(model.selectedAppDir.isEmpty ? (model.projectPath.isEmpty ? "—" : model.projectPath) : model.selectedAppDir)
                    .font(.system(size: 11, design: .monospaced)).foregroundColor(.white.opacity(0.75)).lineLimit(1)
                Spacer()
            }
            if !model.worktrees.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.worktrees) { wt in
                        Button(action: { model.selectedAppDir = wt.appDir }) {
                            HStack(spacing: 8) {
                                Image(systemName: model.selectedAppDir == wt.appDir ? "largecircle.fill.circle" : "circle")
                                    .foregroundColor(model.selectedAppDir == wt.appDir ? Theme.accent : .white.opacity(0.4)).font(.system(size: 11))
                                Text(wt.label).font(.system(size: 11.5, weight: .medium))
                                Text(wt.path).font(.system(size: 10, design: .monospaced)).foregroundColor(Theme.textDim).lineLimit(1)
                                Spacer()
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 10) {
                ActionButton(title: "Choose folder…", icon: "folder.fill", kind: .primary) { pickFolder() }.frame(width: 170)
                ActionButton(title: "New worktree…", icon: "plus.square.on.square") { showAddWT = true }.frame(width: 170)
            }
            Text("“New worktree” creates one under .claude/worktrees/ — the same place Claude Code keeps its isolated-session worktrees — and switches to it.")
                .font(.system(size: 11)).foregroundColor(Theme.textDim)
        }
        .sheet(isPresented: $showAddWT) { AddWorktreeSheet() }
    }
    private func pickFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.allowsMultipleSelection = false
        if p.runModal() == .OK, let url = p.url {
            let candidate = url.path + "/apps/midnight-mobile"
            let appDir = FileManager.default.fileExists(atPath: candidate) ? candidate : url.path
            model.selectedAppDir = appDir
            model.setProjectPath(url.path)
        }
    }
}

struct AddWorktreeSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var branch = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New worktree").font(.system(size: 16, weight: .bold))
            Text("Creates .claude/worktrees/<name> (where Claude Code keeps worktrees) and switches mm to build/run from it.")
                .font(.system(size: 11.5)).foregroundColor(Theme.textDim)
            field("Name") { TextField("e.g. feature-x", text: $name).textFieldStyle(.roundedBorder) }
            field("New branch (optional — blank uses current)") { TextField("e.g. feature-x", text: $branch).textFieldStyle(.roundedBorder) }
            HStack {
                Spacer()
                ActionButton(title: "Cancel", icon: "xmark") { dismiss() }.frame(width: 110)
                ActionButton(title: "Create", icon: "checkmark", kind: .primary, disabled: name.isEmpty) {
                    model.addWorktree(name: name, branch: branch); dismiss()
                }.frame(width: 120)
            }
        }
        .padding(22).frame(width: 460).background(Theme.panel)
    }
    @ViewBuilder private func field<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.textDim)
            c()
        }
    }
}

// MARK: - Console

struct ConsoleView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "terminal.fill").font(.system(size: 11)).foregroundColor(Theme.accent2)
                Text("Console").font(.system(size: 12, weight: .semibold))
                if model.running {
                    ProgressView().controlSize(.small).scaleEffect(0.6)
                    Text(model.currentTask.isEmpty ? "running…" : model.currentTask)
                        .font(.system(size: 11)).foregroundColor(Theme.textDim).lineLimit(1)
                }
                Spacer()
                if model.running {
                    Button(action: { model.stop() }) { Label("Stop", systemImage: "stop.fill").font(.system(size: 11)) }
                        .buttonStyle(.plain).foregroundColor(Theme.bad)
                }
                Button(action: { model.clearLog() }) { Label("Clear", systemImage: "trash").font(.system(size: 11)) }
                    .buttonStyle(.plain).foregroundColor(.white.opacity(0.6))
            }
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Theme.panel)
            Divider().overlay(Color.white.opacity(0.06))
            ScrollViewReader { proxy in
                ScrollView {
                    Text(cleaned(model.log))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(14)
                    Color.clear.frame(height: 1).id("bottom")
                }
                .onChange(of: model.log) { _ in proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .background(Color.black.opacity(0.35))
        }
    }
    private func cleaned(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{001B}»", with: "▸")
    }
}
