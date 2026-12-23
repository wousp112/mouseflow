import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0.processIdentifier != getpid() }) {
            exit(0) // another copy already runs
        }
        NSApp.mainMenu = Self.makeMainMenu()
        let state = AppState.shared
        let item = StatusItemController(state: state)
        statusItem = item
        state.onUIChange = { [weak item] in item?.refresh() }
        state.start()

        let arguments = ProcessInfo.processInfo.arguments
        if let tab = arguments.compactMap({ $0.hasPrefix("--settings=") ? SettingsTab(rawValue: String($0.dropFirst(11))) : nil }).first {
            SettingsWindow.shared.show(tab: tab, activate: false)
        } else if state.store.origin != .existing {
            // First run only, and without taking focus.
            SettingsWindow.shared.show(tab: .general, activate: false)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindow.shared.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppState.shared.stop()
    }

    /// An accessory app has no visible menu bar, but its windows still need the key equivalents.
    private static func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem()
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            holder.submenu = menu
            main.addItem(holder)
        }
        add("MouseFlow", [NSMenuItem(title: "退出 MouseFlow", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")])
        add("窗口", [NSMenuItem(title: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
                   NSMenuItem(title: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")])
        return main
    }
}
