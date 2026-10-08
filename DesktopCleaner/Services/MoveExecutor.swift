import Foundation

final class MoveExecutor {
    private let fm = FileManager.default

    func previewDestination(source: URL, toDirectory directory: URL) -> URL {
        uniqueDestinationURL(in: directory, fileName: source.lastPathComponent)
    }

    func move(source: URL, toDirectory directory: URL) throws -> URL {
        try FileIntegrity.requireSafePathComponents(source, allowMissingComponents: false, fileManager: fm)
        try FileIntegrity.requireSafePathComponents(directory, allowMissingComponents: true, fileManager: fm)
        let sourceIdentity = try FileIntegrity.identity(of: source, fileManager: fm)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileIntegrity.requireSafePathComponents(directory, allowMissingComponents: false, fileManager: fm)

        let finalURL = previewDestination(source: source, toDirectory: directory)
        guard !fm.fileExists(atPath: finalURL.path) else {
            throw FileIntegrity.safetyError("Destination appeared before copy; move refused")
        }

        do {
            try fm.copyItem(at: source, to: finalURL)
            let destinationIdentity = try FileIntegrity.identity(of: finalURL, fileManager: fm)
            guard destinationIdentity.size == sourceIdentity.size,
                  destinationIdentity.sha256 == sourceIdentity.sha256 else {
                throw FileIntegrity.safetyError("Copied destination failed SHA-256 verification")
            }

            let finalSourceIdentity = try FileIntegrity.identity(of: source, fileManager: fm)
            let finalDestinationIdentity = try FileIntegrity.identity(of: finalURL, fileManager: fm)
            guard finalSourceIdentity == sourceIdentity,
                  finalDestinationIdentity == destinationIdentity else {
                throw FileIntegrity.safetyError("Source or destination changed during copy; source preserved")
            }

            try FileIntegrity.removeVerifiedFile(
                at: source,
                expectedIdentity: sourceIdentity,
                fileManager: fm
            )
            return finalURL
        } catch {
            // Never remove either path after a failed or incomplete operation.
            throw error
        }
    }

    private func uniqueDestinationURL(in directory: URL, fileName: String) -> URL {
        let ext = (fileName as NSString).pathExtension
        let base = (fileName as NSString).deletingPathExtension

        var candidate = directory.appendingPathComponent(fileName)
        var idx = 1
        while fm.fileExists(atPath: candidate.path) {
            let next = ext.isEmpty ? "\(base) (\(idx))" : "\(base) (\(idx)).\(ext)"
            candidate = directory.appendingPathComponent(next)
            idx += 1
        }
        return candidate
    }
}
