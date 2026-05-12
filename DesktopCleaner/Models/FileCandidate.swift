import Foundation

struct FileCandidate: Equatable {
    let url: URL
    let name: String
    let ext: String
    let modifiedAt: Date
    let isHidden: Bool
    let isDirectory: Bool
    let isSymlink: Bool
    let isLocked: Bool
}
