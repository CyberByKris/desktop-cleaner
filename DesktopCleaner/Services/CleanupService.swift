import Foundation

final class CleanupService: @unchecked Sendable {
    private let settingsStore: SettingsStore
    private let scanner: DesktopScanning
    private let classifier: FileClassifier
    private let pathBuilder: PathBuilder
    private let moveExecutor: MoveExecutor
    private let rollbackManager: RollbackManager
    private let logger: LoggerService
    private let systemConditionMonitor: SystemConditionMonitor

    init(
        settingsStore: SettingsStore,
        scanner: DesktopScanning,
        classifier: FileClassifier,
        pathBuilder: PathBuilder,
        moveExecutor: MoveExecutor,
        rollbackManager: RollbackManager,
        logger: LoggerService,
        systemConditionMonitor: SystemConditionMonitor
    ) {
        self.settingsStore = settingsStore
        self.scanner = scanner
        self.classifier = classifier
        self.pathBuilder = pathBuilder
        self.moveExecutor = moveExecutor
        self.rollbackManager = rollbackManager
        self.logger = logger
        self.systemConditionMonitor = systemConditionMonitor
    }

    func runBlocking(
        trigger: RunTrigger,
        cancellationController: RunCancellationController,
        progress: @escaping (RunProgress) -> Void
    ) -> RunSummary {
        let startedAt = Date()
        let settings: AppSettings
        do {
            settings = try settingsStore.load()
        } catch {
            return RunSummary(
                moved: 0,
                simulated: 0,
                skipped: 0,
                errors: 1,
                totalEligible: 0,
                peakResidentMemoryMB: 0,
                wasCancelled: false,
                mode: .live,
                durationSeconds: 0
            )
        }

        let mode = executionMode(for: settings)
        let runId = logger.startRun(trigger: trigger, settings: settings)
        let initialMemoryMB = ProcessMemory.residentMemoryMB()
        var peakMemoryMB = initialMemoryMB
        logger.logMessage(runId: runId, message: "mode=\(mode.rawValue) initialMemoryMB=\(initialMemoryMB)")

        if mode == .live && settings.safeRollbackEnabled {
            rollbackManager.pruneExpiredArchives(retentionDays: settings.rollbackRetentionDays)
            logger.logMessage(runId: runId, message: "safeRollback enabled retentionDays=\(settings.rollbackRetentionDays)")
        }

        let files: [FileCandidate]
        do {
            files = try scanner.scanDesktop()
        } catch {
            let summary = makeSummary(
                moved: 0,
                simulated: 0,
                skipped: 0,
                errors: 1,
                totalEligible: 0,
                peakResidentMemoryMB: peakMemoryMB,
                wasCancelled: false,
                mode: mode,
                startedAt: startedAt
            )
            logger.finishRun(runId: runId, summary: summary)
            return summary
        }

        let now = Date()
        var eligibleCount = 0
        var skipped = 0
        var transientSkipped = 0

        for file in files {
            if cancellationController.isCancelled() {
                logger.logMessage(runId: runId, message: "cancelled during planning")
                let summary = makeSummary(
                    moved: 0,
                    simulated: 0,
                    skipped: skipped,
                    errors: 0,
                    totalEligible: eligibleCount,
                    peakResidentMemoryMB: peakMemoryMB,
                    wasCancelled: true,
                    mode: mode,
                    startedAt: startedAt
                )
                logger.finishRun(runId: runId, summary: summary)
                return summary
            }

            if shouldSkipTransientFile(file) {
                transientSkipped += 1
            }

            if plannedItem(for: file, settings: settings, now: now) != nil {
                eligibleCount += 1
            } else {
                skipped += 1
            }
        }

        if transientSkipped > 0 {
            logger.logMessage(runId: runId, message: "skipped transientFiles=\(transientSkipped)")
        }

        var moved = 0
        var simulated = 0
        var errors = 0
        var processed = 0
        let clock = ContinuousClock()
        var lastProgressEmission = clock.now

        progress(.init(
            total: eligibleCount,
            processed: 0,
            moved: 0,
            simulated: 0,
            skipped: skipped,
            errors: 0,
            currentFile: "",
            residentMemoryMB: initialMemoryMB,
            isCancelling: false,
            mode: mode
        ))

        for file in files {
            if cancellationController.isCancelled() {
                logger.logMessage(runId: runId, message: "cancelled during processing processed=\(processed) moved=\(moved) errors=\(errors)")
                let residentMemoryMB = ProcessMemory.residentMemoryMB()
                peakMemoryMB = max(peakMemoryMB, residentMemoryMB)
                progress(.init(
                    total: eligibleCount,
                    processed: processed,
                    moved: moved,
                    simulated: simulated,
                    skipped: skipped,
                    errors: errors,
                    currentFile: "Cancelling...",
                    residentMemoryMB: residentMemoryMB,
                    isCancelling: true,
                    mode: mode
                ))
                let summary = makeSummary(
                    moved: moved,
                    simulated: simulated,
                    skipped: skipped,
                    errors: errors,
                    totalEligible: eligibleCount,
                    peakResidentMemoryMB: peakMemoryMB,
                    wasCancelled: true,
                    mode: mode,
                    startedAt: startedAt
                )
                logger.finishRun(runId: runId, summary: summary)
                return summary
            }

            guard let item = plannedItem(for: file, settings: settings, now: now) else {
                continue
            }

            processed += 1
            autoreleasepool {
                do {
                    let dir = pathBuilder.destinationDirectory(root: item.destinationRoot, category: item.category, date: item.file.modifiedAt)
                    let execution = try execute(item: item, directory: dir, mode: mode, settings: settings, runId: runId)
                    if execution.didMove {
                        moved += 1
                    } else {
                        simulated += 1
                    }

                    logger.logFileEvent(runId: runId, event: FileEvent(
                        timestamp: Date(),
                        sourcePath: item.file.url.path,
                        destinationPath: execution.destinationURL.path,
                        category: item.category,
                        status: statusForMode(mode),
                        message: execution.message
                    ))
                } catch {
                    errors += 1
                    logger.logFileEvent(runId: runId, event: FileEvent(
                        timestamp: Date(),
                        sourcePath: item.file.url.path,
                        destinationPath: nil,
                        category: item.category,
                        status: "error",
                        message: error.localizedDescription
                    ))
                }
            }

            let residentMemoryMB = ProcessMemory.residentMemoryMB()
            peakMemoryMB = max(peakMemoryMB, residentMemoryMB)
            let adaptiveDelay = systemConditionMonitor.adaptiveDelay(settings: settings)

            let shouldEmitProgress =
                processed == eligibleCount ||
                processed == 1 ||
                processed.isMultiple(of: 10) ||
                adaptiveDelay > 0 ||
                lastProgressEmission.duration(to: clock.now) >= .milliseconds(150)

            if shouldEmitProgress {
                lastProgressEmission = clock.now
                progress(.init(
                    total: eligibleCount,
                    processed: processed,
                    moved: moved,
                    simulated: simulated,
                    skipped: skipped,
                    errors: errors,
                    currentFile: item.file.name,
                    residentMemoryMB: residentMemoryMB,
                    isCancelling: false,
                    mode: mode
                ))
            }

            if processed == 1 || processed.isMultiple(of: 25) || processed == eligibleCount {
                let snapshot = systemConditionMonitor.snapshot()
                logger.logMessage(
                    runId: runId,
                    message: "progress processed=\(processed) total=\(eligibleCount) moved=\(moved) simulated=\(simulated) errors=\(errors) residentMemoryMB=\(residentMemoryMB) loadPerCore=\(snapshot.loadPercentPerCore) idleSeconds=\(Int(snapshot.idleSeconds))"
                )
            }

            if adaptiveDelay > 0 {
                logger.logMessage(runId: runId, message: "throttle delaySeconds=\(String(format: "%.2f", adaptiveDelay))")
                Thread.sleep(forTimeInterval: adaptiveDelay)
            }
        }

        let summary = makeSummary(
            moved: moved,
            simulated: simulated,
            skipped: skipped,
            errors: errors,
            totalEligible: eligibleCount,
            peakResidentMemoryMB: peakMemoryMB,
            wasCancelled: false,
            mode: mode,
            startedAt: startedAt
        )
        logger.finishRun(runId: runId, summary: summary)
        return summary
    }

    private func execute(
        item: (file: FileCandidate, category: CategoryType, destinationRoot: URL),
        directory: URL,
        mode: RunExecutionMode,
        settings: AppSettings,
        runId: UUID
    ) throws -> (destinationURL: URL, message: String, didMove: Bool) {
        switch mode {
        case .live:
            let finalDestination = moveExecutor.previewDestination(source: item.file.url, toDirectory: directory)
            if settings.safeRollbackEnabled {
                let protectedMove = try rollbackManager.protectedMove(
                    source: item.file.url,
                    finalDestination: finalDestination,
                    runId: runId,
                    category: item.category
                )
                logger.logMessage(runId: runId, message: "rollback archive created")
                return (protectedMove.destinationURL, "rollback retained for \(settings.rollbackRetentionDays)d", true)
            }
            let destinationURL = try moveExecutor.move(source: item.file.url, toDirectory: directory)
            return (destinationURL, "ok", true)
        case .dryRun, .benchmark:
            let destinationURL = moveExecutor.previewDestination(source: item.file.url, toDirectory: directory)
            return (destinationURL, messageForMode(mode), false)
        }
    }

    private func executionMode(for settings: AppSettings) -> RunExecutionMode {
        if settings.benchmarkModeEnabled { return .benchmark }
        if settings.dryRunEnabled { return .dryRun }
        return .live
    }

    private func statusForMode(_ mode: RunExecutionMode) -> String {
        switch mode {
        case .live:
            return "moved"
        case .dryRun:
            return "dry-run"
        case .benchmark:
            return "benchmark"
        }
    }

    private func messageForMode(_ mode: RunExecutionMode) -> String {
        switch mode {
        case .live:
            return "ok"
        case .dryRun:
            return "planned only"
        case .benchmark:
            return "simulated only"
        }
    }

    private func makeSummary(
        moved: Int,
        simulated: Int,
        skipped: Int,
        errors: Int,
        totalEligible: Int,
        peakResidentMemoryMB: Int,
        wasCancelled: Bool,
        mode: RunExecutionMode,
        startedAt: Date
    ) -> RunSummary {
        RunSummary(
            moved: moved,
            simulated: simulated,
            skipped: skipped,
            errors: errors,
            totalEligible: totalEligible,
            peakResidentMemoryMB: peakResidentMemoryMB,
            wasCancelled: wasCancelled,
            mode: mode,
            durationSeconds: Date().timeIntervalSince(startedAt)
        )
    }

    private func plannedItem(
        for file: FileCandidate,
        settings: AppSettings,
        now: Date
    ) -> (file: FileCandidate, category: CategoryType, destinationRoot: URL)? {
        if file.isDirectory || file.isHidden || file.isSymlink || file.isLocked || shouldSkipTransientFile(file) {
            return nil
        }

        let category = classifier.classify(file)
        guard let cat = settings.category(category), cat.enabled, !cat.destinationPath.isEmpty else {
            return nil
        }

        let age = Self.ageDays(since: file.modifiedAt, now: now)
        guard age >= cat.daysOld else {
            return nil
        }

        return (file, category, URL(fileURLWithPath: cat.destinationPath))
    }

    private func shouldSkipTransientFile(_ file: FileCandidate) -> Bool {
        file.name.hasPrefix("~$")
    }

    static func ageDays(since date: Date, now: Date) -> Int {
        let seconds = now.timeIntervalSince(date)
        if seconds <= 0 { return 0 }
        return Int(seconds / 86_400)
    }
}
