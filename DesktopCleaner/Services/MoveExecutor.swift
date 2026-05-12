import Foundation

final class MoveExecutor {
    private let fm = FileManager.default

    func move(source: URL, toDirectory directory: URL) throws -> URL {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)

        let finalURL = uniqueDestinationURL(in: directory, fileName: source.lastPathComponent)

        do {
            try fm.moveItem(at: source, to: finalURL)
            return finalURL
        } catch {
            do {
                try fm.copyItem(at: source, to: finalURL)
                try verifyCopied(source: source, destination: finalURL)
                try fm.removeItem(at: source)
                return finalURL
            } catch {
                if fm.fileExists(atPath: finalURL.path) {
                    try? fm.removeItem(at: finalURL)
                }
                throw error
            }
        }
    }

    private func verifyCopied(source: URL, destination: URL) throws {
        let sourceAttrs = try fm.attributesOfItem(atPath: source.path)
        let destAttrs = try fm.attributesOfItem(atPath: destination.path)
        let sourceSize = sourceAttrs[.size] as? NSNumber
        let destSize = destAttrs[.size] as? NSNumber

        guard sourceSize == destSize else {
            throw NSError(domain: "DesktopCleaner", code: 1001, userInfo: [NSLocalizedDescriptionKey: "Copy verification failed"])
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
