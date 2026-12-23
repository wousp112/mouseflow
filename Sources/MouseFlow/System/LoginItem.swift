import Foundation
import ServiceManagement

enum LoginItem {
    enum Status: String, Codable {
        case enabled, requiresApproval, notRegistered, notFound

        var label: String {
            switch self {
            case .enabled: return "已启用"
            case .requiresApproval: return "需在系统设置的登录项中批准"
            case .notRegistered, .notFound: return "未启用"
            }
        }
    }

    static var status: Status {
        switch SMAppService.mainApp.status {
        case .enabled: return .enabled
        case .requiresApproval: return .requiresApproval
        case .notRegistered: return .notRegistered
        default: return .notFound
        }
    }

    /// Makes the system state match the setting. Only the installed app may register itself.
    static func sync(enabled: Bool) {
        guard Bundle.main.bundlePath == "/Applications/MouseFlow.app" else { return }
        do {
            if enabled {
                if status != .enabled { try SMAppService.mainApp.register() }
            } else if status == .enabled || status == .requiresApproval {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("MouseFlow: login item update failed: \(error)")
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
