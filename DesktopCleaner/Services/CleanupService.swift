import Foundation

final class CleanupService {
    private let settingsStore: SettingsStore
    private let scanner: DesktopScanner
    private let classifier: FileClassifier
    private let pathBuilder: PathBuilder
    private let moveExecutor: MoveExecutor
    private let logger: LoggerService

    init(
        settingsStore: SettingsStore,
        scanner: DesktopScanner,
        classifier: FileClassifier,
        pathBuilder: PathBuilder,
        moveExecutor: MoveExecutor,
        logger: LoggerService
    ) {
        self.settingsStore = settingsStore
        self.scanner = scanner
        self.classifier = classifier
        self.pathBuilder = pathBuilder
        self.moveExecutor = moveExecutor
        self.logger = logger
    }

    func run(trigger: RunTrigger, progress: @escaping (RunProgress) -> Void) async -> RunSummary {
        let settings: AppSettings
        do {
            settings = try settingsStore.load()
        } catch {
            return RunSummary(moved: 0, skipped: 0, errors: 1, totalEligible: 0)
        }

        let runId = logger.startRun(trigger: trigger, settings: settings)

        var files: [FileCandidate] = []
        do {
            files = try scanner.scanDesktop()
        } catch {
            logger.finishRun(runId: runId, summary: .init(moved: 0, skipped: 0, errors: 1, totalEligible: 0))
            return RunSummary(moved: 0, skipped: 0, errors: 1, totalEligible: 0)
        }

        struct WorkItem {
            let file: FileCandidate
            let category: CategoryType
            let destinationRoot: URL
        }

        var work: [WorkItem] = []
        var skipped = 0

        for file in files {
            if file.isDirectory || file.isHidden || file.isSymlink || file.isLocked {
                skipped += 1
                continue
            }

            let category = classifier.classify(file)
            guard let cat = settings.category(category), cat.enabled, !cat.destinationPath.isEmpty else {
                skipped += 1
                continue
            }

            let age = Self.ageDays(since: file.modifiedAt, now: Date())
            if age < cat.daysOld {
                skipped += 1
                continue
            }

            work.append(WorkItem(file: file, category: category, destinationRoot: URL(fileURLWithPath: cat.destinationPath)))
        }

        var moved = 0
        var errors = 0
        var processed = 0

        progress(.init(total: work.count, processed: 0, moved: 0, skipped: skipped, errors: 0, currentFile: ""))

        for item in work {
            processed += 1
            do {
                let dir = pathBuilder.destinationDirectory(root: item.destinationRoot, category: item.category, date: item.file.modifiedAt)
                let dest = try moveExecutor.move(source: item.file.url, toDirectory: dir)
                moved += 1

                logger.logFileEvent(runId: runId, event: FileEvent(
                    timestamp: Date(),
                    sourcePath: item.file.url.path,
                    destinationPath: dest.path,
                    category: item.category,
                    status: "moved",
                    message: "ok"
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

            progress(.init(
                total: work.count,
                processed: processed,
                moved: moved,
                skipped: skipped,
                errors: errors,
                currentFile: item.file.name
            ))
        }

        let summary = RunSummary(moved: moved, skipped: skipped, errors: errors, totalEligible: work.count)
        logger.finishRun(runId: runId, summary: summary)
        return summary
    }

    static func ageDays(since date: Date, now: Date) -> Int {
        let seconds = now.timeIntervalSince(date)
        if seconds <= 0 { return 0 }
        return Int(seconds / 86_400)
    }
}
