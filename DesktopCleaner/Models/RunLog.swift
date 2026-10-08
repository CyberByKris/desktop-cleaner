import Foundation

enum RunTrigger: String, Codable {
    case manual
    case scheduled
}

enum RunExecutionMode: String, Codable {
    case live
    case dryRun
    case benchmark

    var displayName: String {
        switch self {
        case .live:
            return "Live"
        case .dryRun:
            return "Dry Run"
        case .benchmark:
            return "Benchmark"
        }
    }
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
    var simulated: Int
    var skipped: Int
    var errors: Int
    var totalEligible: Int
    var peakResidentMemoryMB: Int
    var wasCancelled: Bool
    var mode: RunExecutionMode
    var durationSeconds: Double
}

struct RunProgress: Equatable {
    var total: Int
    var processed: Int
    var moved: Int
    var simulated: Int
    var skipped: Int
    var errors: Int
    var currentFile: String
    var residentMemoryMB: Int
    var isCancelling: Bool
    var mode: RunExecutionMode
}

struct RunHistoryEntry: Identifiable, Equatable {
    let id: String
    let startedAt: Date
    let trigger: RunTrigger
    let summary: RunSummary
    let logURL: URL
}
