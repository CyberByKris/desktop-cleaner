import Foundation

struct AppSettings: Codable, Equatable {
    var runHour: Int
    var runMinute: Int
    var categories: [CategorySettings]

    static let `default` = AppSettings(
        runHour: 2,
        runMinute: 0,
        categories: CategoryType.allCases.map {
            CategorySettings(type: $0, enabled: false, destinationPath: "", daysOld: 0)
        }
    )

    func category(_ type: CategoryType) -> CategorySettings? {
        categories.first(where: { $0.type == type })
    }

    mutating func update(_ category: CategorySettings) {
        guard let idx = categories.firstIndex(where: { $0.type == category.type }) else { return }
        categories[idx] = category
    }
}

struct CategorySettings: Codable, Equatable, Identifiable {
    var type: CategoryType
    var enabled: Bool
    var destinationPath: String
    var daysOld: Int

    var id: CategoryType { type }
}
