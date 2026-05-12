import Foundation

@MainActor
final class RunViewModel: ObservableObject {
    @Published var isRunning = false
    @Published var progress = RunProgress(total: 0, processed: 0, moved: 0, skipped: 0, errors: 0, currentFile: "")
    @Published var lastSummary: RunSummary?
    @Published var lastRunAt: Date?

    private let cleanupService: CleanupService

    init(cleanupService: CleanupService) {
        self.cleanupService = cleanupService
    }

    func runNow() async {
        await run(trigger: .manual)
    }

    func runScheduled() async {
        await run(trigger: .scheduled)
    }

    private func run(trigger: RunTrigger) async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }

        let summary = await cleanupService.run(trigger: trigger) { [weak self] update in
            Task { @MainActor in
                self?.progress = update
            }
        }
        self.lastSummary = summary
        self.lastRunAt = Date()
    }
}
