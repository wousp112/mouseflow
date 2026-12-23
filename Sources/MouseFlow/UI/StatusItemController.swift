import AppKit

/// Plain NSStatusItem + NSMenu: the menu is built when opened, so nothing runs while it is closed.
final class StatusItemController: NSObject, NSMenuDelegate {
    private let state: AppState
    private var item: NSStatusItem?

    init(state: AppState) {
        self.state = state
        super.init()
        refresh()
    }

    func refresh() {
        guard state.store.config.general.showMenuBarItem else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        if item == nil {
            let new = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            new.button?.image = MenuBarIcon.image
            new.button?.setAccessibilityLabel("MouseFlow")
            let menu = NSMenu()
            menu.delegate = self
            menu.autoenablesItems = false
            new.menu = menu
            item = new
        }
        // Dimmed while MouseFlow is not acting on events.
        let inactive = !state.isTapInstalled || state.frontProfile.bypass
        if item?.button?.appearsDisabled != inactive { item?.button?.appearsDisabled = inactive }
        item?.button?.toolTip = state.isTapInstalled ? "MouseFlow" : "MouseFlow：需要辅助功能权限"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let config = state.store.config

        if !state.isTrusted {
            menu.addItem(action("需要辅助功能权限…", symbol: "exclamationmark.triangle", #selector(requestPermission)))
            menu.addItem(.separator())
        }

        menu.addItem(action("平滑滚动", on: !config.scroll.scrollKillSwitch, #selector(toggleScroll)))
        menu.addItem(action("按键映射", on: !config.general.buttonKillSwitch, #selector(toggleButtons)))
        menu.addItem(.separator())

        if let app = state.frontApp {
            let profile = state.frontProfile
            menu.addItem(.sectionHeader(title: "当前应用"))
            let info = NSMenuItem(title: app.name, action: nil, keyEquivalent: "")
            info.isEnabled = false
            info.subtitle = profile.matched.map { "规则：\($0.summary)" } ?? "跟随全局设置"
            info.image = AppIcons.icon(for: app.bundleID, size: 24)
            menu.addItem(info)
            menu.addItem(action("对“\(app.name)”直通", on: profile.bypass, #selector(toggleBypass)))
            menu.addItem(.separator())
        }

        let settings = action("设置…", #selector(openSettings))
        settings.keyEquivalent = ","
        menu.addItem(settings)
        let quit = NSMenuItem(title: "退出 MouseFlow", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func action(_ title: String, on: Bool = false, symbol: String? = nil, _ selector: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        i.target = self
        i.state = on ? .on : .off
        if let symbol { i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return i
    }

    @objc private func toggleScroll() { state.store.config.scroll.scrollKillSwitch.toggle() }
    @objc private func toggleButtons() { state.store.config.general.buttonKillSwitch.toggle() }
    @objc private func toggleBypass() { state.toggleBypassForFrontApp() }
    @objc private func openSettings() { SettingsWindow.shared.show() }
    @objc private func requestPermission() { PermissionGuide.shared.show() }
}

enum MenuBarIcon {
    /// A mouse whose wheel is a flowing wave; same motif as the app icon.
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            let body = NSBezierPath(roundedRect: NSRect(x: 4.25, y: 1.75, width: 9.5, height: 14.5), xRadius: 4.75, yRadius: 4.75)
            body.lineWidth = 1.5
            body.stroke()
            let wave = NSBezierPath()
            wave.move(to: NSPoint(x: 9, y: 13.25))
            wave.curve(to: NSPoint(x: 9, y: 10.25), controlPoint1: NSPoint(x: 10.6, y: 12.25), controlPoint2: NSPoint(x: 10.6, y: 11.25))
            wave.curve(to: NSPoint(x: 9, y: 7.25), controlPoint1: NSPoint(x: 7.4, y: 9.25), controlPoint2: NSPoint(x: 7.4, y: 8.25))
            wave.lineWidth = 1.5
            wave.lineCapStyle = .round
            wave.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

enum AppIcons {
    static func icon(for bundleID: String, size: CGFloat) -> NSImage {
        let image = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)!
        let copy = image.copy() as! NSImage
        copy.size = NSSize(width: size, height: size)
        return copy
    }
}
