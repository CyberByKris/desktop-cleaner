import Foundation
import Dispatch

@MainActor
final class RunViewModel: ObservableObject {
    @Published var isRunning = false
    @Published var progress = RunProgress(total: 0, processed: 0, moved: 0, simulated: 0, skipped: 0, errors: 0, currentFile: "", residentMemoryMB: 0, isCancelling: false, mode: .live)
    @Published var lastSummary: RunSummary?
    @Published var lastRunAt: Date?
    @Published var schedulerMessage: String?

    private let cleanupService: CleanupService
    private let cancellationController = RunCancellationController()
    private var activeRunTask: Task<Void, Never>?

    init(cleanupService: CleanupService) {
        self.cleanupService = cleanupService
    }

    func runNow() async {
        await run(trigger: .manual)
    }

    func runScheduled() async {
        await run(trigger: .scheduled)
    }

    func startManualRun() {
        start(trigger: .manual)
    }

    func startScheduledRun() {
        start(trigger: .scheduled)
    }

    func noteScheduledDeferral(_ message: String) {
        schedulerMessage = message
    }

    func cancelRun() {
        guard isRunning else { return }
        cancellationController.cancel()
        progress.isCancelling = true
    }

    private func start(trigger: RunTrigger) {
        guard activeRunTask == nil else { return }
        activeRunTask = Task { [weak self] in
            guard let self else { return }
            await self.run(trigger: trigger)
            await MainActor.run {
                self.activeRunTask = nil
            }
        }
    }

    private func run(trigger: RunTrigger) async {
        guard !isRunning else { return }
        cancellationController.reset()
        if trigger == .scheduled {
            schedulerMessage = nil
        }
        progress = RunProgress(
            total: 0,
            processed: 0,
            moved: 0,
            simulated: 0,
            skipped: 0,
            errors: 0,
            currentFile: "Scanning desktop...",
            residentMemoryMB: ProcessMemory.residentMemoryMB(),
            isCancelling: false,
            mode: progress.mode
        )
        isRunning = true
        defer { isRunning = false }

        let cleanupService = self.cleanupService
        let cancellationController = self.cancellationController
        let summary = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let result = cleanupService.runBlocking(trigger: trigger, cancellationController: cancellationController) { update in
                    DispatchQueue.main.async {
                        self?.progress = update
                    }
                }
                continuation.resume(returning: result)
            }
        }
        self.lastSummary = summary
        self.lastRunAt = Date()
        if !summary.wasCancelled && summary.errors == 0 && summary.totalEligible == 0 {
            progress.currentFile = "No eligible files found. Nothing needed to move."
        }
    }
}
