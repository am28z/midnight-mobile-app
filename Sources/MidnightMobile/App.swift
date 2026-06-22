import SwiftUI

@main
struct MidnightMobileApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 940, minHeight: 660)
                .preferredColorScheme(.dark)
                .onAppear { model.refresh() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
    }
}

// MARK: - Theme

enum Theme {
    static let bg = Color(red: 0.05, green: 0.06, blue: 0.12)
    static let panel = Color(red: 0.09, green: 0.10, blue: 0.18)
    static let panel2 = Color(red: 0.12, green: 0.13, blue: 0.22)
    static let accent = Color(red: 0.49, green: 0.42, blue: 0.96)   // violet
    static let accent2 = Color(red: 0.31, green: 0.78, blue: 0.92)  // cyan
    static let good = Color(red: 0.36, green: 0.82, blue: 0.55)
    static let bad = Color(red: 0.95, green: 0.46, blue: 0.45)
    static let textDim = Color.white.opacity(0.55)

    static var headerGradient: LinearGradient {
        LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing)
    }
    static var bgGradient: LinearGradient {
        LinearGradient(colors: [Color(red: 0.06, green: 0.07, blue: 0.15), bg],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

enum Section: String, CaseIterable, Identifiable {
    case dashboard = "Dashboard"
    case emulator = "Emulator"
    case develop = "Develop"
    case builds = "Builds"
    case ship = "Ship"
    case setup = "Setup"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.50percent"
        case .emulator: return "iphone.gen3"
        case .develop: return "hammer.fill"
        case .builds: return "shippingbox.fill"
        case .ship: return "paperplane.fill"
        case .setup: return "wrench.and.screwdriver.fill"
        }
    }
    var subtitle: String {
        switch self {
        case .dashboard: return "Status & health"
        case .emulator: return "AVDs, start, reset, add models"
        case .develop: return "Build, run, install, logs"
        case .builds: return "Local builds + EAS downloads"
        case .ship: return "Expo login, cloud build, OTA"
        case .setup: return "Dependencies & project folder"
        }
    }
}

// MARK: - Root

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @State private var section: Section = .dashboard

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(section: $section)
                .frame(width: 232)
            Divider().overlay(Color.white.opacity(0.06))
            VStack(spacing: 0) {
                TargetBar()
                Divider().overlay(Color.white.opacity(0.06))
                if model.running { RunningStrip() }
                DetailPane(section: section)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ConsoleView()
                    .frame(height: 220)
            }
            .background(Theme.bg)
        }
        .background(Theme.bgGradient.ignoresSafeArea())
    }
}

struct Sidebar: View {
    @Binding var section: Section
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.headerGradient)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Mobile Toolkit").font(.system(size: 14, weight: .bold))
                    Text("Android / Expo dev").font(.system(size: 11)).foregroundColor(Theme.textDim)
                }
            }
            .padding(.horizontal, 18).padding(.top, 26).padding(.bottom, 22)

            ForEach(Section.allCases) { s in
                SidebarRow(section: s, selected: section == s) { section = s }
            }
            Spacer()
            StatusBadge()
                .padding(.horizontal, 14).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel)
    }
}

struct SidebarRow: View {
    let section: Section
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: section.icon)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 22)
                    .foregroundStyle(selected ? AnyShapeStyle(Theme.headerGradient) : AnyShapeStyle(Color.white.opacity(0.7)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(section.rawValue).font(.system(size: 13, weight: selected ? .semibold : .regular))
                    Text(section.subtitle).font(.system(size: 10)).foregroundColor(Theme.textDim).lineLimit(1)
                }
                Spacer()
            }
            .padding(.vertical, 9).padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(selected ? Theme.accent.opacity(0.16) : (hover ? Color.white.opacity(0.05) : Color.clear))
            )
            .overlay(alignment: .leading) {
                if selected {
                    RoundedRectangle(cornerRadius: 2).fill(Theme.headerGradient)
                        .frame(width: 3, height: 22).padding(.leading, 2)
                }
            }
            .contentShape(Rectangle())
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10).padding(.vertical, 1)
        .onHover { hover = $0 }
    }
}

struct RunningStrip: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            ProgressView().progressViewStyle(.linear).tint(Theme.accent)
                .scaleEffect(x: 1, y: 0.7, anchor: .center)
            HStack(spacing: 9) {
                Image(systemName: "hourglass").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.headerGradient)
                Text(model.currentTask.isEmpty ? "Working…" : model.currentTask)
                    .font(.system(size: 11.5, weight: .medium)).foregroundColor(.white.opacity(0.9)).lineLimit(1)
                Text("· output streaming below").font(.system(size: 10)).foregroundColor(Theme.textDim)
                Spacer()
                Button(action: { model.stop() }) {
                    Label("Stop", systemImage: "stop.fill").font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.plain).foregroundColor(Theme.bad)
            }
            .padding(.horizontal, 18).padding(.vertical, 7)
        }
        .background(Theme.accent.opacity(0.12))
    }
}

struct TargetBar: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 14) {
            // device target
            HStack(spacing: 7) {
                Image(systemName: "scope").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.headerGradient)
                Text("Target").font(.system(size: 12, weight: .semibold))
                Picker("", selection: $model.target) {
                    Text("Auto (first)").tag("")
                    ForEach(model.devices, id: \.self) { Text(AppModel.deviceLabel($0)).tag($0) }
                }
                .labelsHidden().frame(width: 200)
                .disabled(model.devices.isEmpty)
                .help("Which connected device every action runs on")
            }
            Divider().frame(height: 18).overlay(Color.white.opacity(0.1))
            // git worktree source
            HStack(spacing: 7) {
                Image(systemName: "arrow.triangle.branch").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.headerGradient)
                Text("Worktree").font(.system(size: 12, weight: .semibold))
                Picker("", selection: $model.selectedAppDir) {
                    ForEach(model.worktrees) { wt in Text(wt.label).tag(wt.appDir) }
                }
                .labelsHidden().frame(width: 190)
                .disabled(model.worktrees.count < 2)
                .help("Which git worktree (or main) builds & processes run from")
            }
            Spacer()
            Button(action: { model.refresh() }) {
                Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.plain).foregroundColor(.white.opacity(0.7))
            .help("Rescan devices & worktrees")
        }
        .padding(.horizontal, 18).padding(.vertical, 9)
        .background(Theme.panel.opacity(0.55))
    }
}

struct StatusBadge: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let connected = !model.devices.isEmpty
        let shown = model.target.isEmpty ? (model.devices.first ?? "no device") : model.target
        HStack(spacing: 8) {
            Circle().fill(connected ? Theme.good : Theme.bad).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(connected ? shown : "no device")
                    .font(.system(size: 11, weight: .medium)).foregroundColor(.white.opacity(0.8)).lineLimit(1)
                Text(model.target.isEmpty ? "target: auto" : "target: pinned")
                    .font(.system(size: 9)).foregroundColor(Theme.textDim)
            }
            Spacer()
            if model.refreshing { ProgressView().controlSize(.small).scaleEffect(0.7) }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.panel2))
    }
}
