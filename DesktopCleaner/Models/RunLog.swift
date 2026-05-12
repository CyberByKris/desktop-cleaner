import Foundation

enum RunTrigger: String, Codable {
    case manual
    case scheduled
}

struct FileEvent: Codable {
    let timestamp: Date
    let sourcePath: String
    let destinationPath: String?
    let category: CategoryType?
    let status: String
    let message: String
}

struct RunSummary: Codable, Equatable {
    var moved: Int
    var skipped: Int
    var errors: Int
    var totalEligible: Int
}

struct RunProgress: Equatable {
    var total: Int
    var processed: Int
    var moved: Int
    var skipped: Int
    var errors: Int
    var currentFile: String
}
