import AppKit
import SwiftUI

struct ButtonsPane: View {
    @EnvironmentObject private var store: ConfigStore

    private static let buttons = 3...8

    private var free: [Int] {
        Self.buttons.filter { n in !store.config.remaps.contains { $0.button == n } }
    }

    var body: some View {
        Form {
            Section {
                Toggle("按键映射", isOn: $store.config.general.buttonKillSwitch.inverted)
                Toggle("拖拽时锁定指针", isOn: $store.config.general.lockPointerDuringDrag)
            }
            ForEach($store.config.remaps) { $mapping in
                Section {
                    ActionRow(title: "单击", action: $mapping.clickEffect)
                    ActionRow(title: "双击", action: $mapping.doubleClickEffect)
                    ActionRow(title: "长按", action: $mapping.holdEffect)
                    Picker("按住并拖拽", selection: $mapping.dragEffect) {
                        ForEach(DragEffect.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("按住并滚动", selection: $mapping.scrollModifier) {
                        ForEach(ScrollModifier.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    HStack {
                        Text(Self.name(mapping.button))
                        Spacer()
                        Button {
                            store.config.remaps.removeAll { $0.id == mapping.id }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("删除这个按键的映射")
                    }
                }
            }
            Section {
                Menu("添加按键") {
                    ForEach(free, id: \.self) { n in
                        Button(Self.name(n)) {
                            store.config.remaps.append(ButtonMapping(button: n))
                            store.config.remaps.sort { $0.button < $1.button }
                        }
                    }
                }
                .fixedSize()
                .disabled(free.isEmpty)
            } footer: {
                Footnote("设置双击后，这个按键的单击会晚约 0.3 秒触发，用来等待第二次点击。")
            }
        }
    }

    static func name(_ button: Int) -> String {
        switch button {
        case 3: return "中键"
        case 4: return "侧键 4（通常是后退）"
        case 5: return "侧键 5（通常是前进）"
        default: return "按键 \(button)"
        }
    }
}

private struct ActionRow: View {
    let title: String
    @Binding var action: ButtonAction

    var body: some View {
        Picker(title, selection: Binding(
            get: { action.type },
            set: { action = ButtonAction($0, shortcut: $0 == .keyboardShortcut ? action.shortcut : nil) }
        )) {
            ForEach(EffectType.allCases) { type in
                // A click with no action keeps its native behaviour; other triggers simply do nothing.
                Text(type == .none && title != "单击" ? "无" : type.label).tag(type)
            }
        }
        if action.type == .keyboardShortcut {
            LabeledContent("\(title)快捷键") {
                HStack(spacing: Sp.s) {
                    ShortcutRecorder(shortcut: $action.shortcut)
                    ShortcutPresets(shortcut: $action.shortcut)
                }
            }
        }
    }
}

private struct ShortcutPresets: View {
    @Binding var shortcut: KeyShortcut?

    private static let presets: [(String, KeyShortcut)] = [
        ("后退", KeyShortcut(keyCode: 33, modifiers: [.command])),
        ("前进", KeyShortcut(keyCode: 30, modifiers: [.command])),
        ("关闭标签页", KeyShortcut(keyCode: 13, modifiers: [.command])),
        ("新建标签页", KeyShortcut(keyCode: 17, modifiers: [.command])),
        ("恢复标签页", KeyShortcut(keyCode: 17, modifiers: [.shift, .command])),
        ("拷贝", KeyShortcut(keyCode: 8, modifiers: [.command])),
        ("粘贴", KeyShortcut(keyCode: 9, modifiers: [.command])),
        ("撤销", KeyShortcut(keyCode: 6, modifiers: [.command]))
    ]

    var body: some View {
        Menu("常用") {
            ForEach(Self.presets, id: \.0) { name, preset in
                Button("\(name)  \(preset.label)") { shortcut = preset }
            }
        }
        .fixedSize()
    }
}

/// Click, then press the key combination. Escape cancels.
private struct ShortcutRecorder: View {
    @Binding var shortcut: KeyShortcut?
    @State private var monitor: Any?

    var body: some View {
        Button {
            if monitor == nil { start() } else { stop() }
        } label: {
            Text(monitor != nil ? "请按下快捷键…" : shortcut?.label ?? "点击录制")
                .frame(minWidth: 96)
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection([.control, .option, .shift, .command])
            if event.keyCode != 53 || !mods.isEmpty {
                shortcut = KeyShortcut(keyCode: event.keyCode, modifiers: KeyShortcut.Modifier.from(mods))
            }
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if monitor != nil { monitor = nil }
    }
}

extension KeyShortcut.Modifier {
    static func from(_ flags: NSEvent.ModifierFlags) -> [Self] {
        var result: [Self] = []
        if flags.contains(.control) { result.append(.control) }
        if flags.contains(.option) { result.append(.option) }
        if flags.contains(.shift) { result.append(.shift) }
        if flags.contains(.command) { result.append(.command) }
        return result
    }
}
