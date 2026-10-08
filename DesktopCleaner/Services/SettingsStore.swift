import Foundation

protocol SettingsStore {
    func load() throws -> AppSettings
    func save(_ settings: AppSettings) throws
}

final class JSONSettingsStore: SettingsStore {
    private let fm = FileManager.default

    private var settingsURL: URL {
        appSupportDirectory.appendingPathComponent("settings.json")
    }

    private var appSupportDirectory: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DesktopCleaner", isDirectory: true)
    }

    func load() throws -> AppSettings {
        if !fm.fileExists(atPath: settingsURL.path) {
            try save(.default)
            return .default
        }
        let data = try Data(contentsOf: settingsURL)
        return try JSONDecoder().decode(AppSettings.self, from: data)
    }

    func save(_ settings: AppSettings) throws {
        try fm.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        let data = try JSONEncoder.pretty.encode(settings)
        try data.write(to: settingsURL, options: .atomic)
    }
}

final class InMemorySettingsStore: SettingsStore {
    private var settings: AppSettings

    init(settings: AppSettings = .default) {
        self.settings = settings
    }

    func load() throws -> AppSettings {
        settings
    }

    func save(_ settings: AppSettings) throws {
        self.settings = settings
    }
}

private extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
