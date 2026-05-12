import Foundation

enum CategoryType: String, Codable, CaseIterable, Identifiable {
    case screenshots
    case images
    case documents
    case other

    var id: String { rawValue }

    var folderName: String {
        switch self {
        case .screenshots: return "Screenshots"
        case .images: return "Images"
        case .documents: return "Documents"
        case .other: return "Other"
        }
    }
}
