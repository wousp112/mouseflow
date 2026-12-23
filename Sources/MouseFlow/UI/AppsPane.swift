import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AppsPane: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var store: ConfigStore

    var body: some View {
        Form {
            if let app = state.frontApp {
                Section("当前前台应用") {
                    LabeledContent {
                        HStack(spacing: Sp.s) {
                            Text("直通")
                            Toggle("直通", isOn: Binding(
                                get: { state.frontProfile.bypass },
                                set: { if $0 != state.frontProfile.bypass { state.toggleBypassForFrontApp() } }))
                                .labelsHidden().toggleStyle(.switch)
                        }
                    } label: {
                        AppLabel(bundleID: app.bundleID, name: app.name,
                                 detail: state.frontProfile.matched?.summary ?? "跟随全局")
                    }
                }
            }
            ForEach($store.config.appProfiles) { $profile in
                Section {
                    LabeledContent {
                        Button {
                            store.config.appProfiles.removeAll { $0.id == profile.id }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("删除规则")
                    } label: {
                        AppLabel(bundleID: profile.bundleID, name: profile.name, detail: profile.bundleID)
                    }
                    Toggle("直通：滚轮和按键保持原样", isOn: $profile.bypass)
                    if !profile.bypass {
                        OverridePicker(title: "平滑度", value: $profile.smooth, options: Self.levels)
                        OverridePicker(title: "速度", value: $profile.speed, options: Self.levels)
                        OverridePicker(title: "滚动方向", value: $profile.reverseDirection,
                                       options: [("反向", true), ("不反向", false)])
                    }
                }
            }
            Section {
                Menu("添加应用") {
                    ForEach(candidates, id: \.bundleID) { app in
                        Button {
                            add(app)
                        } label: {
                            Image(nsImage: AppIcons.icon(for: app.bundleID, size: 16))
                            Text(app.name)
                        }
                    }
                    Divider()
                    Button("从“应用程序”文件夹选择…", action: chooseFromDisk)
                }
                .fixedSize()
            } footer: {
                Footnote("应用在前台时规则生效。直通适合游戏、远程桌面和 CAD。")
            }
        }
    }

    private static let levels = ThreeLevel.allCases.map { ($0.label, $0) }

    /// Running apps with a Dock icon that have no rule yet.
    private var candidates: [RunningApp] {
        let taken = Set(store.config.appProfiles.map(\.bundleID))
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .compactMap { app in app.bundleIdentifier.map { RunningApp(bundleID: $0, name: app.localizedName ?? $0) } }
            .filter { !taken.contains($0.bundleID) && seen.insert($0.bundleID).inserted }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    private func add(_ app: RunningApp) {
        guard !store.config.appProfiles.contains(where: { $0.bundleID == app.bundleID }) else { return }
        store.config.appProfiles.append(AppProfile(bundleID: app.bundleID, name: app.name))
    }

    private func chooseFromDisk() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        add(RunningApp(bundleID: id, name: FileManager.default.displayName(atPath: url.path)))
    }
}

private struct AppLabel: View {
    let bundleID: String
    let name: String
    let detail: String

    var body: some View {
        HStack(spacing: Sp.s) {
            Image(nsImage: AppIcons.icon(for: bundleID, size: 32))
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct OverridePicker<Value: Hashable>: View {
    let title: String
    @Binding var value: Value?
    let options: [(String, Value)]

    var body: some View {
        Picker(title, selection: $value) {
            Text("跟随全局").tag(Value?.none)
            Divider()
            ForEach(options, id: \.1) { Text($0.0).tag(Value?.some($0.1)) }
        }
    }
}
