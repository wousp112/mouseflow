import Combine
import Foundation

final class ConfigStore: ObservableObject {
    static let shared: ConfigStore = {
        // Lets a development build run without touching the installed app's settings.
        if let dir = ProcessInfo.processInfo.environment["MOUSEFLOW_CONFIG_DIR"] {
            return ConfigStore(fileURL: URL(fileURLWithPath: dir).appendingPathComponent("config.json"), legacyURL: nil)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ConfigStore(fileURL: support.appendingPathComponent("MouseFlow/config.json"),
                           legacyURL: support.appendingPathComponent("MMFClone/config.json"))
    }()

    enum Origin: Equatable { case existing, migrated, defaults, recovered }

    @Published var config: MouseFlowConfig {
        didSet {
            guard oldValue != config else { return }
            save()
            onChange?(oldValue, config)
        }
    }

    /// Called after every effective change with (old, new).
    var onChange: ((MouseFlowConfig, MouseFlowConfig) -> Void)?

    let fileURL: URL
    let origin: Origin

    init(fileURL: URL, legacyURL: URL?) {
        self.fileURL = fileURL
        (config, origin) = Self.load(fileURL: fileURL, legacyURL: legacyURL)
        if origin != .existing { save() }
    }

    private static func load(fileURL: URL, legacyURL: URL?) -> (MouseFlowConfig, Origin) {
        if let data = try? Data(contentsOf: fileURL) {
            if let c = try? JSONDecoder().decode(MouseFlowConfig.self, from: data) { return (c, .existing) }
            // Keep the unreadable file so hand edits are never lost.
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("config.unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? data.write(to: backup)
            return (MouseFlowConfig(), .recovered)
        }
        if let legacyURL, let data = try? Data(contentsOf: legacyURL),
           let migrated = migrate(legacy: data) {
            return (migrated, .migrated)
        }
        return (MouseFlowConfig(), .defaults)
    }

    /// MMFClone's schema is a subset of ours; only launch-at-login is forced on.
    static func migrate(legacy data: Data) -> MouseFlowConfig? {
        guard var c = try? JSONDecoder().decode(MouseFlowConfig.self, from: data) else { return nil }
        c.general.launchAtLogin = true
        return c
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(config).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("MouseFlow: saving config failed: \(error)")
        }
    }
}
