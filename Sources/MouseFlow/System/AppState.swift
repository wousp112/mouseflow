import AppKit
import Combine

struct RunningApp: Equatable {
    let bundleID: String
    let name: String
}

/// Wires config, permissions, frontmost app and the event tap together.
/// Published values are assigned only when they really change.
final class AppState: ObservableObject {
    static let shared = AppState(store: .shared)

    @Published private(set) var isTrusted = false
    @Published private(set) var isTapInstalled = false
    @Published private(set) var loginItem = LoginItem.Status.notRegistered
    /// Last frontmost app other than MouseFlow: what the UI talks about.
    @Published private(set) var frontApp: RunningApp?

    let store: ConfigStore
    let tap = EventTapController()
    var onUIChange: (() -> Void)?

    /// The real frontmost app, which rules are matched against.
    private var frontmostBundleID: String?
    private var permissionTimer: Timer?
    private var observers: [NSObjectProtocol] = []

    init(store: ConfigStore) {
        self.store = store
    }

    func start() {
        store.onChange = { [weak self] old, new in self?.configChanged(old, new) }
        tap.onPermissionLost = { [weak self] in self?.refreshPermission() }

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                self?.frontmostChanged(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
            })
        let distributed = DistributedNotificationCenter.default()
        observers.append(distributed.addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
                // Sent slightly before the new state is readable.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.refreshPermission() }
            })
        observers.append(distributed.addObserver(
            forName: RuntimeStatus.refreshRequest, object: nil, queue: .main) { [weak self] _ in
                self?.refreshPermission()
                self?.refreshLoginItem()
                self?.writeStatus()
            })

        LoginItem.sync(enabled: store.config.general.launchAtLogin)
        refreshLoginItem()
        frontmostChanged(NSWorkspace.shared.frontmostApplication)
        refreshPermission()
        writeStatus()
    }

    func stop() {
        tap.uninstall()
    }

    // MARK: Changes

    private func configChanged(_ old: MouseFlowConfig, _ new: MouseFlowConfig) {
        tap.processor.update(config: new, frontmost: frontmostBundleID)
        if old.general.launchAtLogin != new.general.launchAtLogin {
            LoginItem.sync(enabled: new.general.launchAtLogin)
            refreshLoginItem()
            writeStatus()
        }
        onUIChange?()
    }

    private func frontmostChanged(_ app: NSRunningApplication?) {
        frontmostBundleID = app?.bundleIdentifier
        tap.processor.update(config: store.config, frontmost: frontmostBundleID)
        if let app, let id = app.bundleIdentifier, app.processIdentifier != getpid() {
            let new = RunningApp(bundleID: id, name: app.localizedName ?? id)
            if new != frontApp { frontApp = new }
        }
        onUIChange?()
    }

    func refreshPermission() {
        let trusted = Accessibility.isTrusted
        if trusted { tap.install() } else if tap.isInstalled { tap.uninstall() }
        // Poll only while waiting for the user to grant access.
        if tap.isInstalled {
            permissionTimer?.invalidate()
            permissionTimer = nil
        } else if permissionTimer == nil {
            let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.refreshPermission() }
            t.tolerance = 0.5
            RunLoop.main.add(t, forMode: .common)
            permissionTimer = t
        }
        guard trusted != isTrusted || tap.isInstalled != isTapInstalled else { return }
        isTrusted = trusted
        isTapInstalled = tap.isInstalled
        writeStatus()
        onUIChange?()
    }

    func refreshLoginItem() {
        let status = LoginItem.status
        if status != loginItem { loginItem = status }
    }

    // MARK: Front app rule

    var frontProfile: EffectiveProfile { store.config.effective(for: frontApp?.bundleID) }

    func toggleBypassForFrontApp() {
        guard let app = frontApp else { return }
        store.config.setBypass(!frontProfile.bypass, bundleID: app.bundleID, name: app.name)
    }

    private func writeStatus() {
        RuntimeStatus(accessibilityTrusted: Accessibility.isTrusted,
                      tapInstalled: tap.isInstalled,
                      motionTapEnabled: tap.isMotionTapEnabled,
                      loginItem: LoginItem.status,
                      refreshRate: Displays.refreshRateUnderPointer(),
                      scrollTimerRunning: tap.processor.engine.isTimerRunning,
                      wheelEvents: tap.processor.stats.wheelEvents,
                      framesPosted: tap.processor.engine.framesPosted).write()
    }
}
