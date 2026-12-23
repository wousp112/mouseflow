import Foundation

/// Snapshot for scripts/verify.sh. Permission and login-item state are only
/// readable from inside the running app, so it writes them out on request.
struct RuntimeStatus: Codable {
    static let refreshRequest = Notification.Name("\(Bundle.main.bundleIdentifier ?? "MouseFlow").refreshStatus")

    var pid = getpid()
    var bundleID = Bundle.main.bundleIdentifier
    var version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    var updatedAt = Date()
    var accessibilityTrusted: Bool
    var tapInstalled: Bool
    var motionTapEnabled: Bool
    var loginItem: LoginItem.Status
    var refreshRate: Int
    var scrollTimerRunning: Bool
    var wheelEvents: Int
    var framesPosted: Int

    func write() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let url = ConfigStore.shared.fileURL.deletingLastPathComponent().appendingPathComponent("status.json")
        try? encoder.encode(self).write(to: url, options: .atomic)
    }
}
