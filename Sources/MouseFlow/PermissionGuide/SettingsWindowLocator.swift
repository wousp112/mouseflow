import AppKit
import CoreGraphics

/// Finds the main System Settings window. Bounds need no Screen Recording permission.
struct SettingsWindowLocator {
    struct Window: Equatable {
        let id: CGWindowID
        /// Window-server coordinates (origin top-left).
        let bounds: CGRect
        let isOnScreen: Bool
    }

    static let bundleID = "com.apple.systempreferences"

    static func locate() -> Window? {
        let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).map(\.processIdentifier))
        guard !pids.isEmpty,
              let list = CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        return pick(from: list, ownedBy: pids)
    }

    /// Cheap lookup of a window that is already known.
    static func refresh(_ id: CGWindowID) -> Window? {
        var value = UnsafeRawPointer(bitPattern: UInt(id))
        guard let ids = CFArrayCreate(nil, &value, 1, nil),
              let info = (CGWindowListCreateDescriptionFromArray(ids) as? [[String: Any]])?.first else { return nil }
        return parse(info)
    }

    /// The largest ordinary window; visible ones win over hidden ones.
    static func pick(from list: [[String: Any]], ownedBy pids: Set<pid_t>) -> Window? {
        list.filter {
            guard let pid = $0[kCGWindowOwnerPID as String] as? Int else { return false }
            return pids.contains(pid_t(pid)) && $0[kCGWindowLayer as String] as? Int == 0
        }
        .compactMap(parse)
        .filter { $0.bounds.width >= 400 && $0.bounds.height >= 300 }
        .max { a, b in
            if a.isOnScreen != b.isOnScreen { return b.isOnScreen }
            return a.bounds.width * a.bounds.height < b.bounds.width * b.bounds.height
        }
    }

    private static func parse(_ info: [String: Any]) -> Window? {
        guard let id = info[kCGWindowNumber as String] as? Int,
              let dict = info[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: dict) else { return nil }
        return Window(id: CGWindowID(id), bounds: bounds, isOnScreen: info[kCGWindowIsOnscreen as String] as? Bool ?? false)
    }
}
