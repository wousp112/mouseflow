import Combine
import Foundation

final class ConfigStore: ObservableObject {
    static let shared: ConfigStore = {
        // Lets a development build run without touching the installed app's settings.
        if let dir = ProcessInfo.processInfo.environment["MOUSEFLOW_CONFIG_DIR"] {
            return ConfigStore(fileURL: URL(fileURLWithPath: dir).appendingPathComponent("config.json"))
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ConfigStore(fileURL: support.appendingPathComponent("MouseFlow/config.json"))
    }()

    enum Origin: Equatable { case existing, defaults, recovered }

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

    init(fileURL: URL) {
        self.fileURL = fileURL
        (config, origin) = Self.load(fileURL: fileURL)
        if origin != .existing { save() }
    }

    private static func load(fileURL: URL) -> (MouseFlowConfig, Origin) {
        if let data = try? Data(contentsOf: fileURL) {
            if let c = try? JSONDecoder().decode(MouseFlowConfig.self, from: data) { return (c, .existing) }
            // Keep the unreadable file so hand edits are never lost.
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("config.unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? data.write(to: backup)
            return (MouseFlowConfig(), .recovered)
        }
        return (MouseFlowConfig(), .defaults)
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
