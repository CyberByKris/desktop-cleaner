import Foundation

enum RollbackOperationState: String, Codable {
    case prepared
    case completed
}

enum RollbackFaultPoint {
    case afterArchiveVerified
    case afterDestinationVerified
    case beforeSourceRemoval
}

struct ProtectedMoveResult {
    let destinationURL: URL
    let archiveURL: URL
    let manifestURL: URL
}

struct UndoMoveResult {
    let restoredURL: URL
    let removedDestination: Bool
    let destinationWasMissing: Bool
    let rollbackCleanedUp: Bool
    let warning: String?
}

struct RollbackEntry: Identifiable, Equatable {
    let id: String
    let runId: String
    let archivedAt: Date
    let sourcePath: String
    let archivePath: String
    let destinationPath: String
    let category: String
    let operationState: RollbackOperationState?
    let archiveIdentity: FileIdentity?
    let destinationIdentity: FileIdentity?

    var sourceURL: URL { URL(fileURLWithPath: sourcePath) }
    var archiveURL: URL { URL(fileURLWithPath: archivePath) }
    var destinationURL: URL { URL(fileURLWithPath: destinationPath) }
    var fileName: String { sourceURL.lastPathComponent }
    var isVerifiedForUndo: Bool {
        operationState == .completed && archiveIdentity != nil && destinationIdentity != nil
    }
}

private struct RollbackManifest: Codable {
    let id: String
    let runId: String
    let archivedAt: Date
    let sourcePath: String
    let archivePath: String
    let destinationPath: String
    let category: String
    let operationState: RollbackOperationState?
    let archiveIdentity: FileIdentity?
    let destinationIdentity: FileIdentity?
}

final class RollbackManager: @unchecked Sendable {
    private let fm: FileManager
    private let rootDirectory: URL
    private let failureInjector: ((RollbackFaultPoint) throws -> Void)?

    private var archivesDirectory: URL {
        rootDirectory.appendingPathComponent("archives", isDirectory: true)
    }

    private var manifestsDirectory: URL {
        rootDirectory.appendingPathComponent("manifests", isDirectory: true)
    }

    init(
        rootDirectory: URL? = nil,
        fileManager: FileManager = .default,
        failureInjector: ((RollbackFaultPoint) throws -> Void)? = nil
    ) {
        self.fm = fileManager
        if let rootDirectory {
            self.rootDirectory = rootDirectory.standardizedFileURL
        } else {
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.rootDirectory = base.appendingPathComponent("DesktopCleaner/rollback", isDirectory: true)
        }
        self.failureInjector = failureInjector
    }

    func listEntries() -> [RollbackEntry] {
        guard let urls = try? fm.contentsOfDirectory(
            at: manifestsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let decoder = JSONDecoder()
        return urls.compactMap { url -> RollbackManifest? in
            guard isSafeDescendant(url, of: manifestsDirectory),
                  let data = try? Data(contentsOf: url) else { return nil }
            return try? decoder.decode(RollbackManifest.self, from: data)
        }
        .map(entry(from:))
        .sorted { $0.archivedAt > $1.archivedAt }
    }

    func restoreCopy(entry: RollbackEntry) throws -> URL {
        let archiveIdentity = try verifiedArchiveIdentity(for: entry)
        let restoreDirectory = entry.sourceURL.deletingLastPathComponent().standardizedFileURL
        try requireSafePath(restoreDirectory, allowMissingLeaf: false)
        let restoreURL = uniqueDestinationURL(in: restoreDirectory, fileName: entry.sourceURL.lastPathComponent)

        try fm.copyItem(at: entry.archiveURL, to: restoreURL)
        do {
            let restoredIdentity = try FileIntegrity.identity(of: restoreURL, fileManager: fm)
            guard restoredIdentity.size == archiveIdentity.size,
                  restoredIdentity.sha256 == archiveIdentity.sha256 else {
                throw FileIntegrity.safetyError("Restored copy failed SHA-256 verification")
            }
            return restoreURL
        } catch {
            // The new path was created by this operation. Preserve it for manual recovery.
            throw error
        }
    }

    func undoMove(entry: RollbackEntry) throws -> UndoMoveResult {
        guard entry.operationState == .completed,
              let expectedDestination = entry.destinationIdentity else {
            throw FileIntegrity.safetyError("Rollback record lacks verified completion metadata")
        }

        let expectedArchive = try verifiedArchiveIdentity(for: entry)
        try requireSafePath(entry.sourceURL.deletingLastPathComponent(), allowMissingLeaf: false)

        guard !itemExists(at: entry.sourceURL) else {
            throw FileIntegrity.safetyError("Original source path is occupied; undo refused")
        }

        let destinationWasMissing = !itemExists(at: entry.destinationURL)
        if !destinationWasMissing {
            let currentDestination = try FileIntegrity.identity(of: entry.destinationURL, fileManager: fm)
            guard currentDestination == expectedDestination else {
                throw FileIntegrity.safetyError("Organized destination changed or was replaced; undo refused")
            }
        }

        let temporaryRestore = entry.sourceURL.deletingLastPathComponent()
            .appendingPathComponent(".desktopcleaner-restore-\(UUID().uuidString).tmp")
        try fm.copyItem(at: entry.archiveURL, to: temporaryRestore)
        let temporaryIdentity = try FileIntegrity.identity(of: temporaryRestore, fileManager: fm)
        guard temporaryIdentity.size == expectedArchive.size,
              temporaryIdentity.sha256 == expectedArchive.sha256 else {
            throw FileIntegrity.safetyError("Temporary restore failed SHA-256 verification")
        }

        guard !itemExists(at: entry.sourceURL) else {
            throw FileIntegrity.safetyError("Original source path became occupied; restored fixture retained for recovery")
        }

        do {
            try fm.linkItem(at: temporaryRestore, to: entry.sourceURL)
        } catch {
            throw FileIntegrity.safetyError("Unable to publish restored source without overwrite; temporary restore retained")
        }
        try? fm.removeItem(at: temporaryRestore)

        let restoredIdentity = try FileIntegrity.identity(of: entry.sourceURL, fileManager: fm)
        guard restoredIdentity.size == expectedArchive.size,
              restoredIdentity.sha256 == expectedArchive.sha256 else {
            return UndoMoveResult(
                restoredURL: entry.sourceURL,
                removedDestination: false,
                destinationWasMissing: destinationWasMissing,
                rollbackCleanedUp: false,
                warning: "Restored source could not be revalidated; no other file was removed"
            )
        }

        var removedDestination = false
        if !destinationWasMissing {
            let finalDestinationIdentity = try FileIntegrity.identity(of: entry.destinationURL, fileManager: fm)
            guard finalDestinationIdentity == expectedDestination else {
                return UndoMoveResult(
                    restoredURL: entry.sourceURL,
                    removedDestination: false,
                    destinationWasMissing: false,
                    rollbackCleanedUp: false,
                    warning: "Destination changed during undo; restored source was preserved and destination was not removed"
                )
            }
            try FileIntegrity.removeVerifiedFile(
                at: entry.destinationURL,
                expectedIdentity: expectedDestination,
                fileManager: fm
            )
            removedDestination = true
        }

        let rollbackCleanedUp = cleanupVerifiedRollback(entry: entry, expectedArchive: expectedArchive)
        return UndoMoveResult(
            restoredURL: entry.sourceURL,
            removedDestination: removedDestination,
            destinationWasMissing: destinationWasMissing,
            rollbackCleanedUp: rollbackCleanedUp,
            warning: rollbackCleanedUp ? nil : "Restore completed, but rollback cleanup needs manual review"
        )
    }

    func pruneExpiredArchives(retentionDays: Int) {
        guard retentionDays > 0 else { return }
        let cutoff = Date().addingTimeInterval(TimeInterval(-retentionDays * 86_400))

        for entry in listEntries() where entry.operationState == .completed && entry.archivedAt < cutoff {
            guard let expectedArchive = entry.archiveIdentity else { continue }
            _ = cleanupVerifiedRollback(entry: entry, expectedArchive: expectedArchive)
        }
    }

    func protectedMove(
        source: URL,
        finalDestination: URL,
        runId: UUID,
        category: CategoryType
    ) throws -> ProtectedMoveResult {
        let normalizedSource = source
        let normalizedDestination = finalDestination

        try requireSafePath(normalizedSource, allowMissingLeaf: false)
        try requireSafePath(normalizedDestination.deletingLastPathComponent(), allowMissingLeaf: true)
        guard !itemExists(at: normalizedDestination) else {
            throw FileIntegrity.safetyError("Destination already exists; protected move refused")
        }

        let sourceIdentity = try FileIntegrity.identity(of: normalizedSource, fileManager: fm)
        try createPrivateDirectory(archivesDirectory)
        try createPrivateDirectory(manifestsDirectory)

        let runArchiveDirectory = archivesDirectory.appendingPathComponent(runId.uuidString, isDirectory: true)
        try createPrivateDirectory(runArchiveDirectory)

        let archiveURL = uniqueDestinationURL(in: runArchiveDirectory, fileName: normalizedSource.lastPathComponent)
        try fm.copyItem(at: normalizedSource, to: archiveURL)
        let archiveIdentity = try FileIntegrity.identity(of: archiveURL, fileManager: fm)
        guard archiveIdentity.size == sourceIdentity.size,
              archiveIdentity.sha256 == sourceIdentity.sha256 else {
            throw FileIntegrity.safetyError("Rollback archive failed SHA-256 verification; source preserved")
        }
        try failureInjector?(.afterArchiveVerified)

        try fm.createDirectory(
            at: normalizedDestination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try requireSafePath(normalizedDestination.deletingLastPathComponent(), allowMissingLeaf: false)
        guard !itemExists(at: normalizedDestination) else {
            throw FileIntegrity.safetyError("Destination appeared during move; source preserved")
        }
        try fm.copyItem(at: archiveURL, to: normalizedDestination)
        let destinationIdentity = try FileIntegrity.identity(of: normalizedDestination, fileManager: fm)
        guard destinationIdentity.size == sourceIdentity.size,
              destinationIdentity.sha256 == sourceIdentity.sha256 else {
            throw FileIntegrity.safetyError("Destination failed SHA-256 verification; source preserved")
        }
        try failureInjector?(.afterDestinationVerified)

        let manifest = RollbackManifest(
            id: UUID().uuidString,
            runId: runId.uuidString,
            archivedAt: Date(),
            sourcePath: normalizedSource.path,
            archivePath: archiveURL.path,
            destinationPath: normalizedDestination.path,
            category: category.rawValue,
            operationState: .prepared,
            archiveIdentity: archiveIdentity,
            destinationIdentity: destinationIdentity
        )
        let manifestURL = try writeManifest(manifest)
        try failureInjector?(.beforeSourceRemoval)

        let finalSourceIdentity = try FileIntegrity.identity(of: normalizedSource, fileManager: fm)
        guard finalSourceIdentity == sourceIdentity else {
            throw FileIntegrity.safetyError("Source changed during move; all copies preserved and source not removed")
        }

        let finalArchiveIdentity = try FileIntegrity.identity(of: archiveURL, fileManager: fm)
        let finalDestinationIdentity = try FileIntegrity.identity(of: normalizedDestination, fileManager: fm)
        guard finalArchiveIdentity == archiveIdentity,
              finalDestinationIdentity == destinationIdentity else {
            throw FileIntegrity.safetyError("Verified copy changed before source removal; source preserved")
        }

        try FileIntegrity.removeVerifiedFile(
            at: normalizedSource,
            expectedIdentity: sourceIdentity,
            fileManager: fm
        )
        let completedManifest = RollbackManifest(
            id: manifest.id,
            runId: manifest.runId,
            archivedAt: manifest.archivedAt,
            sourcePath: manifest.sourcePath,
            archivePath: manifest.archivePath,
            destinationPath: manifest.destinationPath,
            category: manifest.category,
            operationState: .completed,
            archiveIdentity: archiveIdentity,
            destinationIdentity: destinationIdentity
        )
        try replaceManifest(completedManifest, at: manifestURL)

        return ProtectedMoveResult(
            destinationURL: normalizedDestination,
            archiveURL: archiveURL,
            manifestURL: manifestURL
        )
    }

    private func verifiedArchiveIdentity(for entry: RollbackEntry) throws -> FileIdentity {
        guard let expectedArchive = entry.archiveIdentity else {
            throw FileIntegrity.safetyError("Rollback archive lacks SHA-256 identity metadata")
        }
        guard isSafeDescendant(entry.archiveURL, of: archivesDirectory) else {
            throw FileIntegrity.safetyError("Rollback archive path escaped the managed vault")
        }
        let currentArchive = try FileIntegrity.identity(of: entry.archiveURL, fileManager: fm)
        guard currentArchive == expectedArchive else {
            throw FileIntegrity.safetyError("Rollback archive changed or was replaced")
        }
        return currentArchive
    }

    private func cleanupVerifiedRollback(entry: RollbackEntry, expectedArchive: FileIdentity) -> Bool {
        guard isSafeDescendant(entry.archiveURL, of: archivesDirectory),
              isSafeDescendant(manifestURL(for: entry), of: manifestsDirectory),
              let currentArchive = try? FileIntegrity.identity(of: entry.archiveURL, fileManager: fm),
              currentArchive == expectedArchive else {
            return false
        }

        do {
            try fm.removeItem(at: entry.archiveURL)
            let manifestURL = manifestURL(for: entry)
            if itemExists(at: manifestURL) {
                try fm.removeItem(at: manifestURL)
            }
            let parent = entry.archiveURL.deletingLastPathComponent()
            if let contents = try? fm.contentsOfDirectory(atPath: parent.path), contents.isEmpty {
                try? fm.removeItem(at: parent)
            }
            return true
        } catch {
            return false
        }
    }

    private func writeManifest(_ manifest: RollbackManifest) throws -> URL {
        let manifestURL = manifestsDirectory.appendingPathComponent("\(manifest.id).json")
        guard isSafeDescendant(manifestURL, of: manifestsDirectory) else {
            throw FileIntegrity.safetyError("Manifest path escaped the managed vault")
        }
        try replaceManifest(manifest, at: manifestURL)
        return manifestURL
    }

    private func replaceManifest(_ manifest: RollbackManifest, at manifestURL: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: manifestURL.path)
    }

    private func entry(from manifest: RollbackManifest) -> RollbackEntry {
        RollbackEntry(
            id: manifest.id,
            runId: manifest.runId,
            archivedAt: manifest.archivedAt,
            sourcePath: manifest.sourcePath,
            archivePath: manifest.archivePath,
            destinationPath: manifest.destinationPath,
            category: manifest.category,
            operationState: manifest.operationState,
            archiveIdentity: manifest.archiveIdentity,
            destinationIdentity: manifest.destinationIdentity
        )
    }

    private func createPrivateDirectory(_ url: URL) throws {
        try requireSafePath(url.deletingLastPathComponent(), allowMissingLeaf: true)
        try fm.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }

    private func uniqueDestinationURL(in directory: URL, fileName: String) -> URL {
        let ext = (fileName as NSString).pathExtension
        let base = (fileName as NSString).deletingPathExtension
        var candidate = directory.appendingPathComponent(fileName)
        var index = 1

        while itemExists(at: candidate) {
            let next = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
            candidate = directory.appendingPathComponent(next)
            index += 1
        }
        return candidate
    }

    private func manifestURL(for entry: RollbackEntry) -> URL {
        manifestsDirectory.appendingPathComponent("\(entry.id).json")
    }

    private func itemExists(at url: URL) -> Bool {
        fm.fileExists(atPath: url.path)
            || (try? fm.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private func isSafeDescendant(_ candidate: URL, of root: URL) -> Bool {
        guard !candidate.pathComponents.contains(".."),
              !candidate.pathComponents.contains(".") else {
            return false
        }
        return candidate.path.hasPrefix(root.path + "/")
    }

    private func requireSafePath(_ url: URL, allowMissingLeaf: Bool) throws {
        guard url.isFileURL,
              url.path.hasPrefix("/"),
              !url.pathComponents.contains(".."),
              !url.pathComponents.contains(".") else {
            throw FileIntegrity.safetyError("Unsafe or non-canonical path")
        }

        let components = url.pathComponents
        var current = URL(fileURLWithPath: "/", isDirectory: true)
        for component in components.dropFirst() {
            current.appendPathComponent(component)
            if !itemExists(at: current) {
                if allowMissingLeaf { continue }
                throw FileIntegrity.safetyError("Required path component does not exist")
            }
            let values = try current.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values.isSymbolicLink == true {
                throw FileIntegrity.safetyError("Symlink path components are not allowed")
            }
        }
    }
}
