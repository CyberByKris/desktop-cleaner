# Desktop Cleaner Xcode Implementation Plan (v1)

## 1. Project Setup
- Xcode template: `App` (macOS, SwiftUI, Swift)
- Product name: `DesktopCleaner`
- Deployment target: macOS 13+ (recommended)
- Sandboxing:
  - If distributed outside App Store, easier full-disk access with user-granted permissions.
  - If sandboxed, use security-scoped bookmarks for destination folders.

## 2. Suggested File Structure
```
DesktopCleaner/
  App/
    DesktopCleanerApp.swift
    AppState.swift
  Models/
    AppSettings.swift
    CategoryType.swift
    FileCandidate.swift
    RunLog.swift
  Services/
    SettingsStore.swift
    SchedulerService.swift
    DesktopScanner.swift
    FileClassifier.swift
    PathBuilder.swift
    MoveExecutor.swift
    CleanupService.swift
    LoggerService.swift
  ViewModels/
    SettingsViewModel.swift
    RunViewModel.swift
  Views/
    MainView.swift
    SettingsView.swift
    RunProgressView.swift
    LogView.swift
  Utils/
    DateFormats.swift
    FilenameConflictResolver.swift
```

## 3. Build Order
1. Models + settings persistence
2. Classifier + path builder
3. Scanner + move executor
4. Cleanup orchestrator + progress model
5. Settings UI
6. Main/run/log UI
7. Scheduler wiring
8. Tests

## 4. Core Interfaces
```swift
protocol SettingsStore {
    func load() throws -> AppSettings
    func save(_ settings: AppSettings) throws
}

protocol LoggerService {
    func startRun(trigger: RunTrigger, settings: AppSettings) -> UUID
    func logFileEvent(runId: UUID, event: FileEvent)
    func finishRun(runId: UUID, summary: RunSummary)
}

protocol CleanupService {
    func run(trigger: RunTrigger, progress: @escaping (RunProgress) -> Void) async -> RunSummary
}
```

## 5. Run Flow Wiring
- `RunViewModel.runNow()` calls `CleanupService.run(trigger: .manual)`
- `SchedulerService` computes next fire date and triggers `.scheduled`
- `RunProgressView` subscribes to published progress (`@Published`)

## 6. Security and Permissions Notes
- Desktop access may require user-granted Files & Folders permission (System Settings).
- For picked destination folders, store bookmark data so access survives relaunch.

## 7. Minimal Test Matrix
- `FileClassifierTests`
- `PathBuilderTests`
- `FilenameConflictResolverTests`
- `AgeFilterTests`
- `MoveExecutorTests` (temp directories)

## 8. Definition of Done (Engineering)
- All acceptance criteria from spec met.
- Unit tests pass.
- Manual run + scheduled run validated.
- Log rotation verified (keeps latest 30).
- Duplicate naming verified.
