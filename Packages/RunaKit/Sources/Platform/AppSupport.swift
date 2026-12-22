import Foundation
import OSLog

/// Runa's logger. Never log document text or terminal output.
public enum RunaLog {
    public static func logger(_ category: String) -> Logger {
        Logger(subsystem: "com.marcduerst.runa", category: category)
    }
}

/// Runa's own folder. Nothing of Runa's lies in a user's folder.
public enum AppSupport {
    public static var directory: URL {
        testDirectory ?? URL.applicationSupportDirectory.appending(path: "Runa", directoryHint: .isDirectory)
    }

    /// Tests and screenshots use a folder of their own.
    public static var testDirectory: URL? {
        guard let path = ProcessInfo.processInfo.environment["RUNA_SUPPORT_DIRECTORY"], !path.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}

/// One Codable value in a JSON file.
public struct JSONStore<Value: Codable & Sendable>: Sendable {
    private let url: URL

    public init(name: String, directory: URL = AppSupport.directory) {
        url = directory.appending(path: name)
    }

    public func load() -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    public func save(_ value: Value) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}
