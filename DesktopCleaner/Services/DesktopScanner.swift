import Foundation

final class DesktopScanner {
    private let fm = FileManager.default

    func scanDesktop() throws -> [FileCandidate] {
        let desktop = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop", isDirectory: true)
        let keys: [URLResourceKey] = [
            .nameKey,
            .contentModificationDateKey,
            .isDirectoryKey,
            .isHiddenKey,
            .isSymbolicLinkKey,
            .isUserImmutableKey
        ]

        let urls = try fm.contentsOfDirectory(at: desktop, includingPropertiesForKeys: keys)
        return try urls.map { url in
            let values = try url.resourceValues(forKeys: Set(keys))
            return FileCandidate(
                url: url,
                name: values.name ?? url.lastPathComponent,
                ext: url.pathExtension.lowercased(),
                modifiedAt: values.contentModificationDate ?? .distantPast,
                isHidden: values.isHidden ?? false,
                isDirectory: values.isDirectory ?? false,
                isSymlink: values.isSymbolicLink ?? false,
                isLocked: values.isUserImmutable ?? false
            )
        }
    }
}
