import CryptoKit
import Foundation

struct FileIdentity: Codable, Equatable {
    let device: UInt64
    let inode: UInt64
    let size: UInt64
    let sha256: String
}

enum FileIntegrity {
    static func removeVerifiedFile(
        at url: URL,
        expectedIdentity: FileIdentity,
        fileManager: FileManager = .default
    ) throws {
        let quarantine = url.deletingLastPathComponent()
            .appendingPathComponent(".desktopcleaner-delete-\(UUID().uuidString).recovery")
        guard !fileManager.fileExists(atPath: quarantine.path),
              (try? fileManager.destinationOfSymbolicLink(atPath: quarantine.path)) == nil else {
            throw safetyError("Unable to reserve a safe deletion path")
        }

        try fileManager.moveItem(at: url, to: quarantine)
        let isolatedIdentity: FileIdentity
        do {
            isolatedIdentity = try identity(of: quarantine, fileManager: fileManager)
        } catch {
            try? restoreQuarantinedFile(quarantine, to: url, fileManager: fileManager)
            throw safetyError("Isolated file could not be verified; file preserved for recovery")
        }

        guard isolatedIdentity == expectedIdentity else {
            try? restoreQuarantinedFile(quarantine, to: url, fileManager: fileManager)
            throw safetyError("File identity changed before deletion; file preserved for recovery")
        }

        try fileManager.removeItem(at: quarantine)
    }

    static func requireSafePathComponents(
        _ url: URL,
        allowMissingComponents: Bool,
        fileManager: FileManager = .default
    ) throws {
        guard url.isFileURL,
              url.path.hasPrefix("/"),
              !url.pathComponents.contains(".."),
              !url.pathComponents.contains(".") else {
            throw safetyError("Unsafe or non-canonical path")
        }

        var current = URL(fileURLWithPath: "/", isDirectory: true)
        for component in url.pathComponents.dropFirst() {
            current.appendPathComponent(component)
            let exists = fileManager.fileExists(atPath: current.path)
                || (try? fileManager.destinationOfSymbolicLink(atPath: current.path)) != nil
            if !exists {
                if allowMissingComponents { continue }
                throw safetyError("Required path component does not exist")
            }
            let values = try current.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values.isSymbolicLink == true {
                throw safetyError("Symlink path components are not allowed")
            }
        }
    }

    static func identity(of url: URL, fileManager: FileManager = .default) throws -> FileIdentity {
        try requireRegularNonSymlink(url, fileManager: fileManager)
        let attributes = try fileManager.attributesOfItem(atPath: url.path)

        guard let device = (attributes[.systemNumber] as? NSNumber)?.uint64Value,
              let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
              let size = (attributes[.size] as? NSNumber)?.uint64Value else {
            throw safetyError("Unable to read stable file identity")
        }

        return FileIdentity(
            device: device,
            inode: inode,
            size: size,
            sha256: try sha256(of: url, fileManager: fileManager)
        )
    }

    static func sha256(of url: URL, fileManager: FileManager = .default) throws -> String {
        try requireRegularNonSymlink(url, fileManager: fileManager)
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while true {
            let data = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if data.isEmpty { break }
            hasher.update(data: data)
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func requireRegularNonSymlink(_ url: URL, fileManager: FileManager = .default) throws {
        guard url.isFileURL, url.path.hasPrefix("/") else {
            throw safetyError("Path must be an absolute file URL")
        }

        guard !url.pathComponents.contains(".."),
              !url.pathComponents.contains(".") else {
            throw safetyError("Non-canonical path is not allowed")
        }

        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isSymbolicLink != true, values.isRegularFile == true else {
            throw safetyError("Only regular, non-symlink files are allowed")
        }
    }

    static func safetyError(_ message: String) -> NSError {
        NSError(
            domain: "DesktopCleaner.Safety",
            code: 2001,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }

    private static func restoreQuarantinedFile(
        _ quarantine: URL,
        to original: URL,
        fileManager: FileManager
    ) throws {
        let originalExists = fileManager.fileExists(atPath: original.path)
            || (try? fileManager.destinationOfSymbolicLink(atPath: original.path)) != nil
        guard !originalExists else {
            throw safetyError("Original path became occupied; recovery copy retained")
        }
        try fileManager.moveItem(at: quarantine, to: original)
    }
}
