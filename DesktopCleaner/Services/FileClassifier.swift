import Foundation

final class FileClassifier {
    private let screenshotImageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "webp"]
    private let imageExts: Set<String> = ["png", "jpg", "jpeg", "gif", "bmp", "tiff", "webp", "heic", "raw"]
    private let documentExts: Set<String> = ["pdf", "doc", "docx", "txt", "rtf", "md", "pages", "xls", "xlsx", "ppt", "pptx", "csv", "numbers", "key"]

    func classify(_ file: FileCandidate) -> CategoryType {
        if isScreenshot(file) { return .screenshots }
        if imageExts.contains(file.ext) { return .images }
        if documentExts.contains(file.ext) { return .documents }
        return .other
    }

    private func isScreenshot(_ file: FileCandidate) -> Bool {
        guard screenshotImageExts.contains(file.ext) else { return false }
        let name = file.name.lowercased()
        return name.hasPrefix("screenshot")
            || name.hasPrefix("screen shot")
            || name.hasPrefix("screen recording")
    }
}
