import Foundation

protocol DesktopScanning {
    func scanDesktop() throws -> [FileCandidate]
}

final class DesktopScanner: DesktopScanning {
    private let fm = FileManager.default
    private let desktopDirectory: URL

    init(desktopDirectory: URL? = nil) {
        self.desktopDirectory = desktopDirectory
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop", isDirectory: true)
    }

    func scanDesktop() throws -> [FileCandidate] {
        let keys: [URLResourceKey] = [
            .nameKey,
            .contentModificationDateKey,
            .isDirectoryKey,
            .isHiddenKey,
            .isSymbolicLinkKey,
            .isUserImmutableKey
        ]

        let urls = try fm.contentsOfDirectory(at: desktopDirectory, includingPropertiesForKeys: keys)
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
