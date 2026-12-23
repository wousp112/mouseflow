import AppKit
import SwiftUI

/// The SwiftUI tree exists only while the window is open.
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()

    private var window: NSWindow?
    private let selection = SettingsSelection()

    func show(tab: SettingsTab? = nil, activate: Bool = true) {
        if let tab { selection.tab = tab }
        AppState.shared.refreshLoginItem()
        let w = window ?? makeWindow()
        window = w
        if activate {
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
        } else {
            w.orderFrontRegardless()
        }
    }

    private func makeWindow() -> NSWindow {
        let root = SettingsView(selection: selection)
            .environmentObject(AppState.shared)
            .environmentObject(ConfigStore.shared)
        let w = NSWindow(contentViewController: NSHostingController(rootView: root))
        w.title = selection.tab.title
        w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        w.toolbarStyle = .unified
        w.isReleasedWhenClosed = false
        w.setContentSize(NSSize(width: 760, height: 600))
        w.contentMinSize = NSSize(width: 680, height: 480)
        w.delegate = self
        w.center()
        return w
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window = nil
    }

    func windowDidBecomeKey(_ notification: Notification) {
        AppState.shared.refreshPermission()
        AppState.shared.refreshLoginItem()
    }
}
