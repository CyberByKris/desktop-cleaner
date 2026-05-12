import Foundation

@MainActor
final class AppState: ObservableObject {
    let settingsStore: JSONSettingsStore
    let logger: FileLoggerService
    let scheduler: SchedulerService

    @Published var settingsViewModel: SettingsViewModel
    @Published var runViewModel: RunViewModel

    init() {
        self.settingsStore = JSONSettingsStore()
        self.logger = FileLoggerService()
        self.scheduler = SchedulerService()

        self.settingsViewModel = SettingsViewModel(settingsStore: settingsStore)

        let cleanup = CleanupService(
            settingsStore: settingsStore,
            scanner: DesktopScanner(),
            classifier: FileClassifier(),
            pathBuilder: PathBuilder(),
            moveExecutor: MoveExecutor(),
            logger: logger
        )
        self.runViewModel = RunViewModel(cleanupService: cleanup)

        scheduler.start(settingsProvider: { [weak settingsViewModel] in
            settingsViewModel?.settings ?? AppSettings.default
        }, onFire: { [weak runViewModel] in
            Task { @MainActor in
                guard let runViewModel, !runViewModel.isRunning else { return }
                await runViewModel.runScheduled()
            }
        })
    }
}
