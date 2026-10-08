import Foundation

enum ValidationStatus: Int {
    case pass
    case warning
    case failure

    var label: String {
        switch self {
        case .pass:
            return "Pass"
        case .warning:
            return "Warning"
        case .failure:
            return "Failure"
        }
    }
}

struct ValidationCheck: Identifiable {
    let id = UUID()
    let status: ValidationStatus
    let title: String
    let detail: String
}

@MainActor
final class ValidationViewModel: ObservableObject {
    @Published var checks: [ValidationCheck] = []
    @Published var lastCheckedAt: Date?

    private let settingsStore: SettingsStore
    private let systemConditionMonitor: SystemConditionMonitor
    private let rollbackManager: RollbackManager
    private let fm = FileManager.default
    private let desktopDirectory: URL

    init(
        settingsStore: SettingsStore,
        systemConditionMonitor: SystemConditionMonitor,
        rollbackManager: RollbackManager,
        desktopDirectory: URL? = nil
    ) {
        self.settingsStore = settingsStore
        self.systemConditionMonitor = systemConditionMonitor
        self.rollbackManager = rollbackManager
        self.desktopDirectory = desktopDirectory
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop", isDirectory: true)
        refresh()
    }

    var failureCount: Int {
        checks.filter { $0.status == .failure }.count
    }

    var warningCount: Int {
        checks.filter { $0.status == .warning }.count
    }

    func blockingFailureCount(for settings: AppSettings) -> Int {
        liveRunBlockingChecks(for: settings).count
    }

    func liveRunBlockingMessage(for settings: AppSettings) -> String? {
        let failures = liveRunBlockingChecks(for: settings)
        guard !failures.isEmpty else { return nil }
        if failures.count == 1 {
            return "Live mode blocked: \(failures[0].title)"
        }
        return "Live mode blocked: \(failures.count) issues need attention"
    }

    func refresh() {
        do {
            let settings = try settingsStore.load()
            checks = checks(for: settings)
            lastCheckedAt = Date()
        } catch {
            checks = [
                ValidationCheck(
                    status: .failure,
                    title: "Settings Load Failed",
                    detail: error.localizedDescription
                )
            ]
            lastCheckedAt = Date()
        }
    }

    func checks(for settings: AppSettings) -> [ValidationCheck] {
        var output: [ValidationCheck] = []
        let enabledCategories = settings.categories.filter(\.enabled)

        if enabledCategories.isEmpty {
            output.append(
                ValidationCheck(
                    status: .failure,
                    title: "No Categories Enabled",
                    detail: "Enable at least one category before running cleanup."
                )
            )
        } else {
            output.append(
                ValidationCheck(
                    status: .pass,
                    title: "Categories Enabled",
                    detail: "\(enabledCategories.count) enabled for cleanup."
                )
            )
        }

        let mode: RunExecutionMode = settings.benchmarkModeEnabled ? .benchmark : (settings.dryRunEnabled ? .dryRun : .live)
        switch mode {
        case .benchmark, .dryRun:
            output.append(
                ValidationCheck(
                    status: .pass,
                    title: "Execution Mode",
                    detail: "\(mode.displayName) is non-destructive."
                )
            )
        case .live:
            let status: ValidationStatus = settings.safeRollbackEnabled ? .pass : .failure
            let detail = settings.safeRollbackEnabled
                ? "Live mode is protected by the rollback vault."
                : "Live mode is enabled without rollback protection."
            output.append(
                ValidationCheck(
                    status: status,
                    title: "Execution Mode",
                    detail: detail
                )
            )
        }

        if settings.safeRollbackEnabled {
            output.append(
                ValidationCheck(
                    status: settings.rollbackRetentionDays > 0 ? .pass : .failure,
                    title: "Rollback Retention",
                    detail: "Rollback vault keeps files for \(settings.rollbackRetentionDays) day(s)."
                )
            )
        }

        let scheduledSafetyStatus: ValidationStatus =
            settings.requireUserIdleBeforeScheduledRun && settings.deferWhenSystemBusy ? .pass : .warning
        let scheduledSafetyDetail =
            settings.requireUserIdleBeforeScheduledRun && settings.deferWhenSystemBusy
            ? "Scheduled runs wait for idle time and defer under load."
            : "Scheduled safety gates are partially disabled."
        output.append(
            ValidationCheck(
                status: scheduledSafetyStatus,
                title: "Scheduled Safety",
                detail: scheduledSafetyDetail
            )
        )

        let snapshot = systemConditionMonitor.snapshot()
        let runtimeStatus: ValidationStatus =
            snapshot.loadPercentPerCore > settings.maxLoadPercentPerCore || snapshot.idleSeconds < Double(settings.minimumIdleSeconds)
            ? .warning
            : .pass
        output.append(
            ValidationCheck(
                status: runtimeStatus,
                title: "Current System State",
                detail: "Load \(snapshot.loadPercentPerCore)% per core, idle \(Int(snapshot.idleSeconds))s, app RAM \(snapshot.residentMemoryMB) MB."
            )
        )

        for category in enabledCategories {
            output.append(contentsOf: destinationChecks(for: category))
        }

        let transientCount = transientDesktopFiles().count
        if transientCount > 0 {
            output.append(
                ValidationCheck(
                    status: .warning,
                    title: "Transient Desktop Files",
                    detail: "\(transientCount) temp or lock file(s) will be skipped automatically."
                )
            )
        } else {
            output.append(
                ValidationCheck(
                    status: .pass,
                    title: "Transient Desktop Files",
                    detail: "No known temp or lock files detected on the desktop."
                )
            )
        }

        let rollbackEntryCount = rollbackManager.listEntries().count
        output.append(
            ValidationCheck(
                status: .pass,
                title: "Rollback Vault",
                detail: "\(rollbackEntryCount) archived item(s) currently available."
            )
        )

        return output
    }

    private func liveRunBlockingChecks(for settings: AppSettings) -> [ValidationCheck] {
        guard !(settings.dryRunEnabled || settings.benchmarkModeEnabled) else { return [] }
        return checks(for: settings).filter { $0.status == .failure }
    }

    private func destinationChecks(for category: CategorySettings) -> [ValidationCheck] {
        guard !category.destinationPath.isEmpty else {
            return [
                ValidationCheck(
                    status: .failure,
                    title: "\(category.type.folderName) Destination",
                    detail: "No destination selected."
                )
            ]
        }

        let url = URL(fileURLWithPath: category.destinationPath, isDirectory: true)
        var isDirectory: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isDirectory) {
            if !isDirectory.boolValue {
                return [
                    ValidationCheck(
                        status: .failure,
                        title: "\(category.type.folderName) Destination",
                        detail: "Path exists but is not a folder."
                    )
                ]
            }
        } else {
            return [
                ValidationCheck(
                    status: .failure,
                    title: "\(category.type.folderName) Destination",
                    detail: "Destination folder does not exist. Create or select it explicitly in Settings."
                )
            ]
        }

        guard fm.isWritableFile(atPath: url.path) else {
            return [
                ValidationCheck(
                    status: .failure,
                    title: "\(category.type.folderName) Destination",
                    detail: "Destination is not reported writable. No write probe was performed."
                )
            ]
        }

        return [
            ValidationCheck(
                status: .pass,
                title: "\(category.type.folderName) Destination",
                detail: "Existing directory is reported writable. Passive validation did not create or modify files."
            )
        ]
    }

    private func transientDesktopFiles() -> [URL] {
        guard let urls = try? fm.contentsOfDirectory(at: desktopDirectory, includingPropertiesForKeys: [.nameKey], options: [.skipsSubdirectoryDescendants]) else {
            return []
        }

        return urls.filter { $0.lastPathComponent.hasPrefix("~$") }
    }
}
