import Foundation

final class AppStorage: @unchecked Sendable {
    private let fileManager: FileManager
    private let directoryURL: URL
    private let snapshotURL: URL
    private let settingsURL: URL

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        directoryURL = base.appendingPathComponent("VRChatFriendTracker", isDirectory: true)
        snapshotURL = directoryURL.appendingPathComponent("snapshot-v1.json")
        settingsURL = directoryURL.appendingPathComponent("settings-v1.json")
        try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    func loadSnapshot() -> AppSnapshot {
        guard let data = try? Data(contentsOf: snapshotURL) else { return .empty() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return (try? decoder.decode(AppSnapshot.self, from: data)) ?? .empty()
    }

    func saveSnapshot(_ snapshot: AppSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: snapshotURL, options: .atomic)
    }

    func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsURL) else { return .default }
        return (try? JSONDecoder().decode(AppSettings.self, from: data)) ?? .default
    }

    func saveSettings(_ settings: AppSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        try? data.write(to: settingsURL, options: .atomic)
    }
}

