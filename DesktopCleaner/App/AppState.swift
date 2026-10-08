import Foundation
import AppKit

@MainActor
final class AppState: ObservableObject {
    let settingsStore: SettingsStore
    let logger: FileLoggerService
    let scheduler: SchedulerService
    let systemConditionMonitor: SystemConditionMonitor
    let rollbackManager: RollbackManager
    private let testWorkspace: URL?

    @Published var settingsViewModel: SettingsViewModel
    @Published var runViewModel: RunViewModel
    @Published var rollbackViewModel: RollbackViewModel
    @Published var validationViewModel: ValidationViewModel

    init(testWorkspace: URL? = nil) {
        let settingsStore: SettingsStore
        let logger: FileLoggerService
        let rollbackManager: RollbackManager
        let scanner: DesktopScanning
        let validationDesktopDirectory: URL?

        if let testWorkspace {
            let desktopDirectory = testWorkspace.appendingPathComponent("Desktop", isDirectory: true)
            settingsStore = InMemorySettingsStore()
            logger = FileLoggerService(logsDirectory: testWorkspace.appendingPathComponent("logs", isDirectory: true))
            rollbackManager = RollbackManager(rootDirectory: testWorkspace.appendingPathComponent("rollback", isDirectory: true))
            scanner = DesktopScanner(desktopDirectory: desktopDirectory)
            validationDesktopDirectory = desktopDirectory
        } else {
            settingsStore = JSONSettingsStore()
            logger = FileLoggerService()
            rollbackManager = RollbackManager()
            scanner = DesktopScanner()
            validationDesktopDirectory = nil
        }

        self.settingsStore = settingsStore
        self.logger = logger
        self.scheduler = SchedulerService()
        self.systemConditionMonitor = SystemConditionMonitor()
        self.rollbackManager = rollbackManager
        self.testWorkspace = testWorkspace

        let cleanup = CleanupService(
            settingsStore: settingsStore,
            scanner: scanner,
            classifier: FileClassifier(),
            pathBuilder: PathBuilder(),
            moveExecutor: MoveExecutor(),
            rollbackManager: rollbackManager,
            logger: logger,
            systemConditionMonitor: systemConditionMonitor
        )
        let rollbackViewModel = RollbackViewModel(rollbackManager: rollbackManager)
        let validationViewModel = ValidationViewModel(
            settingsStore: settingsStore,
            systemConditionMonitor: systemConditionMonitor,
            rollbackManager: rollbackManager,
            desktopDirectory: validationDesktopDirectory
        )
        let settingsViewModel = SettingsViewModel(settingsStore: settingsStore, onSave: { [scheduler, weak validationViewModel] in
            scheduler.reschedule()
            Task { @MainActor in
                validationViewModel?.refresh()
            }
        })
        self.runViewModel = RunViewModel(cleanupService: cleanup)
        self.rollbackViewModel = rollbackViewModel
        self.validationViewModel = validationViewModel
        self.settingsViewModel = settingsViewModel

        scheduler.start(settingsProvider: { [weak settingsViewModel] in
            settingsViewModel?.settings ?? AppSettings.default
        }, onFire: { [weak runViewModel, weak settingsViewModel, systemConditionMonitor] in
            let settings = settingsViewModel?.settings ?? AppSettings.default

            let reason = systemConditionMonitor.scheduledRunDeferralReason(settings: settings)
            if let reason {
                Task { @MainActor in
                    runViewModel?.noteScheduledDeferral("Deferred \(settings.deferredRunMinutes)m: \(reason)")
                }
                return .deferred(minutes: settings.deferredRunMinutes)
            }

            Task { @MainActor in
                guard let runViewModel, !runViewModel.isRunning else { return }
                runViewModel.startScheduledRun()
            }
            return .ran
        })
    }

    func runSelfTestAndExit() async {
        guard let testWorkspace else {
            print("SELF-TEST refused: isolated test workspace is unavailable")
            fflush(stdout)
            NSApp.terminate(nil)
            return
        }

        do {
            let result = try IsolatedSafetyTestRunner.runSelfTest(in: testWorkspace)
            print("SELF-TEST isolated=true moved=\(result.moved) simulated=\(result.simulated) sourcePreserved=\(result.sourcePreserved) destinationAbsent=\(result.destinationAbsent)")
        } catch {
            print("SELF-TEST failed safely: \(error.localizedDescription)")
        }

        fflush(stdout)
        NSApp.terminate(nil)
    }

    func runUndoTestAndExit() async {
        guard let testWorkspace else {
            print("UNDO-TEST refused: isolated test workspace is unavailable")
            fflush(stdout)
            NSApp.terminate(nil)
            return
        }

        do {
            let result = try IsolatedSafetyTestRunner.runUndoTest(in: testWorkspace)
            print("UNDO-TEST isolated=true restored=\(result.restored) destinationRemoved=\(result.destinationRemoved) contentVerified=\(result.contentVerified)")
        } catch {
            print("UNDO-TEST failed safely: \(error.localizedDescription)")
        }

        fflush(stdout)
        NSApp.terminate(nil)
    }
}
