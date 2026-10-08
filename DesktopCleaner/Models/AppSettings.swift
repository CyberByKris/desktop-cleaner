import Foundation

struct AppSettings: Codable, Equatable {
    var runHour: Int
    var runMinute: Int
    var dryRunEnabled: Bool
    var benchmarkModeEnabled: Bool
    var requireUserIdleBeforeScheduledRun: Bool
    var minimumIdleSeconds: Int
    var deferWhenSystemBusy: Bool
    var deferredRunMinutes: Int
    var maxLoadPercentPerCore: Int
    var maxResidentMemoryMB: Int
    var safeRollbackEnabled: Bool
    var rollbackRetentionDays: Int
    var categories: [CategorySettings]

    static let `default` = AppSettings(
        runHour: 2,
        runMinute: 0,
        dryRunEnabled: false,
        benchmarkModeEnabled: false,
        requireUserIdleBeforeScheduledRun: true,
        minimumIdleSeconds: 120,
        deferWhenSystemBusy: true,
        deferredRunMinutes: 15,
        maxLoadPercentPerCore: 70,
        maxResidentMemoryMB: 512,
        safeRollbackEnabled: true,
        rollbackRetentionDays: 14,
        categories: CategoryType.allCases.map {
            CategorySettings(type: $0, enabled: false, destinationPath: "", daysOld: 0)
        }
    )

    enum CodingKeys: String, CodingKey {
        case runHour
        case runMinute
        case dryRunEnabled
        case benchmarkModeEnabled
        case requireUserIdleBeforeScheduledRun
        case minimumIdleSeconds
        case deferWhenSystemBusy
        case deferredRunMinutes
        case maxLoadPercentPerCore
        case maxResidentMemoryMB
        case safeRollbackEnabled
        case rollbackRetentionDays
        case categories
    }

    init(
        runHour: Int,
        runMinute: Int,
        dryRunEnabled: Bool,
        benchmarkModeEnabled: Bool,
        requireUserIdleBeforeScheduledRun: Bool,
        minimumIdleSeconds: Int,
        deferWhenSystemBusy: Bool,
        deferredRunMinutes: Int,
        maxLoadPercentPerCore: Int,
        maxResidentMemoryMB: Int,
        safeRollbackEnabled: Bool,
        rollbackRetentionDays: Int,
        categories: [CategorySettings]
    ) {
        self.runHour = runHour
        self.runMinute = runMinute
        self.dryRunEnabled = dryRunEnabled
        self.benchmarkModeEnabled = benchmarkModeEnabled
        self.requireUserIdleBeforeScheduledRun = requireUserIdleBeforeScheduledRun
        self.minimumIdleSeconds = minimumIdleSeconds
        self.deferWhenSystemBusy = deferWhenSystemBusy
        self.deferredRunMinutes = deferredRunMinutes
        self.maxLoadPercentPerCore = maxLoadPercentPerCore
        self.maxResidentMemoryMB = maxResidentMemoryMB
        self.safeRollbackEnabled = safeRollbackEnabled
        self.rollbackRetentionDays = rollbackRetentionDays
        self.categories = categories
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.runHour = try container.decodeIfPresent(Int.self, forKey: .runHour) ?? 2
        self.runMinute = try container.decodeIfPresent(Int.self, forKey: .runMinute) ?? 0
        self.dryRunEnabled = try container.decodeIfPresent(Bool.self, forKey: .dryRunEnabled) ?? false
        self.benchmarkModeEnabled = try container.decodeIfPresent(Bool.self, forKey: .benchmarkModeEnabled) ?? false
        self.requireUserIdleBeforeScheduledRun = try container.decodeIfPresent(Bool.self, forKey: .requireUserIdleBeforeScheduledRun) ?? true
        self.minimumIdleSeconds = try container.decodeIfPresent(Int.self, forKey: .minimumIdleSeconds) ?? 120
        self.deferWhenSystemBusy = try container.decodeIfPresent(Bool.self, forKey: .deferWhenSystemBusy) ?? true
        self.deferredRunMinutes = try container.decodeIfPresent(Int.self, forKey: .deferredRunMinutes) ?? 15
        self.maxLoadPercentPerCore = try container.decodeIfPresent(Int.self, forKey: .maxLoadPercentPerCore) ?? 70
        self.maxResidentMemoryMB = try container.decodeIfPresent(Int.self, forKey: .maxResidentMemoryMB) ?? 512
        self.safeRollbackEnabled = try container.decodeIfPresent(Bool.self, forKey: .safeRollbackEnabled) ?? true
        self.rollbackRetentionDays = try container.decodeIfPresent(Int.self, forKey: .rollbackRetentionDays) ?? 14
        self.categories = try container.decodeIfPresent([CategorySettings].self, forKey: .categories) ?? CategoryType.allCases.map {
            CategorySettings(type: $0, enabled: false, destinationPath: "", daysOld: 0)
        }
    }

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
