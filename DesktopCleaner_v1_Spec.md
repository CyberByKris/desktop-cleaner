# Desktop Cleaner (macOS) v1 Functional Spec

## 1. Product Goal
Desktop Cleaner is a macOS app that automatically organizes files from `~/Desktop` into user-selected destination folders by category on a schedule (default 2:00 AM), then removes the original desktop files after a successful move.

## 2. Scope (v1)
- Categories:
  - Screenshots
  - Images
  - Documents
  - Other
- Per-category settings:
  - Enable/disable
  - Destination folder picker
  - Days Old threshold (integer >= 0)
- Schedule:
  - Daily run time (default 2:00 AM local time)
  - Manual `Run Now`
- File processing:
  - Scan Desktop root only (no recursion)
  - Filter by category and age
  - Move file into organized folder structure
- Folder structure at destination:
  - `<Category>/<YYYY>/<M - MonthName>/`
  - Example: `Screenshots/2026/2 - February/`
- UX:
  - Settings screen
  - Run screen with progress bar (“thermometer”), current file, counts
  - Debug log viewer/export
- Logging:
  - Persistent run logs
  - Per-file success/failure entries

## 3. Out of Scope (v1)
- Cloud sync intelligence (iCloud/Dropbox conflict handling beyond standard file errors)
- File content indexing/search
- OCR or AI classification
- Recursive cleanup of Desktop subfolders

## 4. Default Behavior and Decisions
- Desktop scope: files directly under `~/Desktop` only.
- Date for age check: file modification date.
- Move strategy:
  - Attempt `FileManager.moveItem` first.
  - If cross-volume failure, fallback to copy + verify + delete source.
- Duplicate filename policy: auto-rename with suffix ` (1)`, ` (2)`, etc.
- Hidden files: ignored by default.
- Symlinks/aliases: ignored by default.
- Locked files: skip and log warning.
- Destination unavailable: skip category and log error.
- Deletion safety: source removed only after destination write success.

## 5. Category Rules (v1)
Evaluation order matters:
1. Screenshots
2. Images
3. Documents
4. Other

### 5.1 Screenshots
Match if:
- Extension in image set (`png`, `jpg`, `jpeg`, `heic`, `tiff`, `webp`) AND
- Filename starts with common macOS screenshot patterns:
  - `Screenshot`
  - `Screen Shot`
  - `Screen Recording`

### 5.2 Images
Match by extension:
- `png`, `jpg`, `jpeg`, `gif`, `bmp`, `tiff`, `webp`, `heic`, `raw`

Exclude files already matched as Screenshots.

### 5.3 Documents
Match by extension:
- `pdf`, `doc`, `docx`, `txt`, `rtf`, `md`, `pages`, `xls`, `xlsx`, `ppt`, `pptx`, `csv`, `numbers`, `key`

### 5.4 Other
Any non-directory file not matched above.

## 6. Folder Layout Rules
Given category destination root chosen by user, create if missing:
- `<destination>/<CategoryName>/`
- `<destination>/<CategoryName>/<YYYY>/`
- `<destination>/<CategoryName>/<YYYY>/<M - MonthName>/`

CategoryName format:
- `Screenshots`, `Images`, `Documents`, `Other`

Month format examples:
- `1 - January`
- `2 - February`
- ...
- `12 - December`

Year/month for routing is based on file modification date.

## 7. Scheduling Requirements
- Default daily schedule: 2:00 AM local macOS timezone.
- User can set hour/minute in settings.
- App supports:
  - `Run Now`
  - Automatic scheduled run
- If app is not running at schedule time in v1:
  - Next run occurs at next scheduled window after app relaunch.

## 8. UX Requirements

## 8.1 Main Window
- Status card:
  - Last run time
  - Last result summary (moved/skipped/errors)
  - Next scheduled run
- Actions:
  - `Run Now`
  - `Open Settings`
  - `View Logs`

## 8.2 Settings Screen
Per category row:
- Enable toggle
- Destination folder path + `Choose...`
- Days Old stepper/text field

Global:
- Run time picker (default 2:00 AM)
- `Save`

Validation:
- Enabled category must have destination path.
- Days Old must be >= 0.

## 8.3 Progress/Thermometer
During run, show:
- Progress bar: processed / total eligible files
- Current filename
- Counts:
  - moved
  - skipped
  - errors
- Optional cancel button (safe cancel after current file operation)

## 9. Logging Requirements
Log file location:
- `~/Library/Application Support/DesktopCleaner/logs/`

Per run log:
- Run ID
- Start/end timestamp
- Trigger type (`manual` or `scheduled`)
- Eligible file count
- Per-file events:
  - source path
  - destination path (if moved)
  - action/result
  - reason on skip/error
- Totals summary

Keep latest 30 log files (rotate/delete oldest).

## 10. Suggested App Architecture (SwiftUI)
- `AppSettingsStore`
  - Load/save settings JSON
- `SchedulerService`
  - Computes next run and fires timer while app active
- `DesktopScanner`
  - Enumerates Desktop files and metadata
- `FileClassifier`
  - Applies category rules in order
- `CleanupPlanner`
  - Produces operation plan from settings + file list
- `MoveExecutor`
  - Executes move/copy/delete safely
- `RunProgressModel`
  - Publishes thermometer/progress updates
- `Logger`
  - Structured log writer

## 11. Data Model (Swift)
```swift
struct AppSettings: Codable {
    var runHour: Int = 2
    var runMinute: Int = 0
    var categories: [CategorySettings]
}

struct CategorySettings: Codable, Identifiable {
    var id: CategoryType
    var enabled: Bool
    var destinationPath: String
    var daysOld: Int
}

enum CategoryType: String, Codable, CaseIterable {
    case screenshots, images, documents, other

    var folderName: String {
        switch self {
        case .screenshots: return "Screenshots"
        case .images: return "Images"
        case .documents: return "Documents"
        case .other: return "Other"
        }
    }
}

struct FileCandidate {
    let url: URL
    let name: String
    let ext: String
    let modifiedAt: Date
    let isHidden: Bool
    let isDirectory: Bool
    let isSymlink: Bool
    let isLocked: Bool
}
```

## 12. Run Algorithm (Pseudo)
1. Load settings.
2. Build list of enabled categories with valid destination.
3. Scan `~/Desktop` for files.
4. For each file:
   - Skip hidden/dir/symlink/locked.
   - Classify category.
   - If category disabled, skip.
   - If age < `daysOld`, skip.
   - Build destination directory and final unique filename.
5. Execute move operation safely.
6. Update progress for each file.
7. Write summary log.

## 13. Error Handling
- Permission denied:
  - mark file error and continue.
- Destination create failure:
  - mark category unavailable; continue other categories.
- Copy verification failure:
  - keep source; log hard error.
- Unexpected exception:
  - log and continue next file.

## 14. Acceptance Criteria (v1)
1. User can enable categories, choose destinations, and set Days Old.
2. `Run Now` processes eligible files and shows visible progress.
3. Files are placed in `<Category>/<YYYY>/<M - MonthName>/`.
4. Source files disappear from Desktop only after successful move/copy.
5. Scheduled run defaults to 2:00 AM and is editable.
6. Logs persist across launches and include per-file outcomes.

## 15. Test Plan (Minimum)
- Unit tests:
  - category classification
  - age filter edge cases (0, 1, 30 days)
  - destination path builder
  - duplicate name resolver
- Integration tests:
  - same-volume move
  - cross-volume copy+delete fallback
  - locked file skip
  - destination missing/unavailable behavior

## 16. v2 Candidates
- Background execution when app closed via LaunchAgent.
- Notification after run with summary.
- Recursive subfolder option.
- User-editable extension lists.
- Dry-run mode.
