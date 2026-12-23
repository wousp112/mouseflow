import SwiftUI

struct SettingsView: View {
    @ObservedObject var selection: SettingsSelection

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: Binding(
                get: { selection.tab },
                set: { if let tab = $0, tab != selection.tab { selection.tab = tab } }
            )) { tab in
                Label { Text(tab.title) } icon: { SettingsIcon(tab: tab) }
                    .tag(tab)
            }
            .navigationSplitViewColumnWidth(200)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch selection.tab {
                case .general: GeneralPane()
                case .scroll: ScrollPane()
                case .buttons: ButtonsPane()
                case .apps: AppsPane()
                case .pointer: PointerPane()
                case .diagnostics: DiagnosticsPane()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(selection.tab.title)
        }
    }
}

// MARK: - General

struct GeneralPane: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var store: ConfigStore
    @State private var importMessage: String?
    @State private var confirmReset = false

    var body: some View {
        Form {
            if !state.isTrusted {
                Section {
                    HStack(spacing: Sp.m) {
                        Image(systemName: "hand.raised.fill").font(.title2).foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: Sp.xs) {
                            Text("需要辅助功能权限").font(.headline)
                            Text("在列表中打开 MouseFlow 后立即生效，无需重启。")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("打开系统设置") { PermissionGuide.shared.show() }
                    }
                }
            }
            Section {
                Toggle("平滑滚动", isOn: $store.config.scroll.scrollKillSwitch.inverted)
                Toggle("按键映射", isOn: $store.config.general.buttonKillSwitch.inverted)
            }
            if state.isTrusted {
                Section {
                    LabeledContent("辅助功能权限") {
                        HStack(spacing: Sp.s) {
                            StatusValue(ok: true, text: "已授权")
                            Button("预览权限引导") { PermissionGuide.shared.show(preview: true) }
                        }
                    }
                }
            }
            Section {
                Toggle("登录时启动", isOn: $store.config.general.launchAtLogin)
                LabeledContent("登录项状态") {
                    HStack(spacing: Sp.s) {
                        StatusValue(ok: state.loginItem == .enabled, text: state.loginItem.label)
                        if state.loginItem == .requiresApproval {
                            Button("打开登录项设置") { LoginItem.openSystemSettings() }
                        }
                    }
                }
                Toggle("在菜单栏中显示", isOn: $store.config.general.showMenuBarItem)
            } footer: {
                if !store.config.general.showMenuBarItem {
                    Footnote("隐藏后，再次打开 MouseFlow 即可回到这个窗口。")
                }
            }
            Section {
                LabeledContent("Mac Mouse Fix 配置") {
                    Button("导入") {
                        if let imported = MacMouseFixImporter.importConfig(into: store.config) {
                            store.config = imported
                            importMessage = "已导入滚动和按键设置，指针设置保持不变。"
                        } else {
                            importMessage = "没有找到 Mac Mouse Fix 的配置文件。"
                        }
                    }
                }
                LabeledContent("所有设置") {
                    Button("恢复默认…") { confirmReset = true }
                }
            }
        }
        .alert(importMessage ?? "", isPresented: Binding(
            get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {}
        .confirmationDialog("恢复默认设置？", isPresented: $confirmReset) {
            Button("恢复默认", role: .destructive) { store.config = MouseFlowConfig() }
        } message: {
            Text("按键映射和应用规则会被清空。")
        }
    }
}

// MARK: - Scroll

struct ScrollPane: View {
    @EnvironmentObject private var store: ConfigStore

    var body: some View {
        Form {
            Section {
                Toggle("平滑滚动", isOn: $store.config.scroll.scrollKillSwitch.inverted)
                Group {
                    LevelPicker(title: "平滑度", level: $store.config.scroll.smooth)
                    LevelPicker(title: "速度", level: $store.config.scroll.speed)
                    Toggle("反转滚动方向", isOn: $store.config.scroll.reverseDirection)
                    Toggle("触控板模拟", isOn: $store.config.scroll.trackpadSimulation)
                    Toggle(isOn: $store.config.scroll.precise) {
                        Text("精准滚动")
                        Text("慢慢转动滚轮时，每格移动更短的距离。")
                    }
                }
                .disabled(store.config.scroll.scrollKillSwitch)
            }
            Section("一次滚动的位移曲线") {
                SmoothingPreview(settings: store.config.scroll)
            }
            Section("修饰键") {
                Toggle("⌃ Control  快速滚动", isOn: $store.config.scroll.swiftModifier)
                Toggle("⌥ Option  精准滚动", isOn: $store.config.scroll.preciseModifier)
                Toggle("⇧ Shift  水平滚动", isOn: $store.config.scroll.horizontalModifier)
                Toggle("⌘ Command  放大或缩小", isOn: $store.config.scroll.zoomModifier)
            }
        }
    }
}

/// Distance over time after a 3-line wheel event, from the engine's own formulas.
struct SmoothingPreview: View {
    let settings: ScrollSettings

    private static let duration = 0.6
    private static let lines = 3.0
    private static let maxDistance = ScrollEngine.distance(lines: lines, smooth: .high, speed: .high)

    private var distance: Double {
        ScrollEngine.distance(lines: Self.lines, smooth: settings.smooth, speed: settings.speed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Sp.s) {
            Canvas { context, size in
                func point(_ t: Double) -> CGPoint {
                    let d = distance * (1 - exp(-t / ScrollEngine.timeConstant(settings.smooth)))
                    return CGPoint(x: size.width * t / Self.duration, y: size.height * (1 - d / Self.maxDistance))
                }
                var grid = Path()
                for i in 0...3 {
                    let y = size.height * Double(i) / 3
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(.primary.opacity(0.08)))
                var curve = Path()
                curve.move(to: point(0))
                for i in 1...100 { curve.addLine(to: point(Self.duration * Double(i) / 100)) }
                var area = curve
                area.addLine(to: CGPoint(x: size.width, y: size.height))
                area.addLine(to: CGPoint(x: 0, y: size.height))
                context.fill(area, with: .color(.accentColor.opacity(0.12)))
                context.stroke(curve, with: .color(.accentColor), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            .frame(height: 96)
            HStack {
                Text("0 秒")
                Spacer()
                Text("滚轮 3 行 → \(Int(distance.rounded())) 像素")
                Spacer()
                Text("0.6 秒")
            }
            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.vertical, Sp.xs)
        .accessibilityElement()
        .accessibilityLabel("滚轮 3 行移动 \(Int(distance.rounded())) 像素")
    }
}

// MARK: - Pointer

struct PointerPane: View {
    @EnvironmentObject private var store: ConfigStore

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $store.config.pointer.useSystemAcceleration) {
                    Text("使用系统指针加速")
                    Text("打开时，MouseFlow 完全不接触指针移动。")
                }
            }
            Section {
                slider("灵敏度", $store.config.pointer.sensitivity, 0.2...3, "%.2f×")
                slider("加速", $store.config.pointer.acceleration, 0...2, "%.2f")
            }
            .disabled(store.config.pointer.useSystemAcceleration)
        }
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ format: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: Sp.m) {
                Slider(value: value, in: range).frame(width: 240)
                Text(String(format: format, value.wrappedValue))
                    .monospacedDigit().foregroundStyle(.secondary).frame(width: 48, alignment: .trailing)
            }
        }
    }
}

// MARK: - Diagnostics

struct DiagnosticsPane: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        // Redraws only while this pane is on screen.
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let processor = state.tap.processor
            let engine = processor.engine
            let stats = processor.stats
            Form {
                Section("状态") {
                    LabeledContent("辅助功能权限") {
                        HStack(spacing: Sp.s) {
                            StatusValue(ok: state.isTrusted, text: state.isTrusted ? "已授权" : "未授权")
                            if !state.isTrusted {
                                Button("打开系统设置") { PermissionGuide.shared.show() }
                            }
                        }
                    }
                    LabeledContent("事件拦截") {
                        StatusValue(ok: state.isTapInstalled, text: state.isTapInstalled ? "运行中" : "未运行")
                    }
                    LabeledContent("指针移动", value: state.tap.isMotionTapEnabled ? "正在处理" : "未拦截")
                    LabeledContent("登录项", value: state.loginItem.label)
                }
                Section("环境") {
                    LabeledContent("当前屏幕刷新率", value: "\(Displays.refreshRateUnderPointer()) Hz")
                    LabeledContent("前台应用", value: state.frontApp?.name ?? "—")
                    LabeledContent("应用规则", value: state.frontProfile.matched?.summary ?? "跟随全局")
                }
                Section("滚动") {
                    LabeledContent("最近一次滚轮输入", value: Self.wheel(stats, now: context.date))
                    LabeledContent("滚轮输入次数", value: "\(stats.wheelEvents)")
                    LabeledContent("平滑输出帧数", value: "\(engine.framesPosted)")
                    LabeledContent("累计输出位移", value: "\(Int(engine.pixelsPosted.dy)) 像素（纵向）")
                    LabeledContent("动画", value: engine.isActive ? "运行中，\(engine.currentRefreshRate) Hz" : "已停止")
                }
                Section("按键") {
                    LabeledContent("最近一次按键", value: stats.lastButton.map {
                        "按键 \($0)，\(Self.ago(stats.lastButtonAt, now: context.date))"
                    } ?? "—")
                }
            }
            .monospacedDigit()
        }
    }

    private static func wheel(_ stats: EventProcessor.Stats, now: Date) -> String {
        guard stats.lastWheelAt != nil else { return "—" }
        return "纵 \(Int(stats.lastWheel.dy)) / 横 \(Int(stats.lastWheel.dx)) 行，\(ago(stats.lastWheelAt, now: now))"
    }

    private static func ago(_ date: Date?, now: Date) -> String {
        let s = Int(now.timeIntervalSince(date ?? now))
        return s < 1 ? "刚刚" : (s < 60 ? "\(s) 秒前" : "\(s / 60) 分钟前")
    }
}
