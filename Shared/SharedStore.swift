import Foundation

/// The agent writes one minimal JSON snapshot; the sandboxed widget has read-only access to this
/// one directory. App Groups are avoided so local signing works with a free Apple developer team.
public enum SharedStore {
    static let subdirectory = "GrokUsage"
    static let filename = "usage.json"

    static func realHome() -> URL {
        if let password = getpwuid(getuid()), let directory = password.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: directory), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    public static func directory() -> URL {
        realHome().appendingPathComponent("Library/Application Support/\(subdirectory)", isDirectory: true)
    }

    static var fileURL: URL { directory().appendingPathComponent(filename) }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func save(_ snapshot: UsageSnapshot) throws {
        let manager = FileManager.default
        try manager.createDirectory(
            at: directory(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory().path)
        let data = try encoder().encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
        try? manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    public static func load() -> UsageSnapshot? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? decoder().decode(UsageSnapshot.self, from: data)
    }
}
