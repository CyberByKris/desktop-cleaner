# Desktop Cleaner

Desktop Cleaner is a macOS SwiftUI utility for safely organizing files from the Desktop into dated category folders.

## What it does

- scans the top level of `~/Desktop`
- classifies files into categories such as screenshots, images, documents, and other
- moves files into a dated folder structure
- resolves duplicate names safely
- stores settings and run logs
- includes a scheduler for recurring runs while the app is active

## Open in Xcode

1. Open Xcode.
2. Open `Package.swift` in this folder.
3. Select the `DesktopCleaner` executable scheme.
4. Run.

## Implemented in this repo

- SwiftUI app shell
  - main window
  - settings window
  - logs viewer
  - progress thermometer
- core services
  - desktop scanning
  - file classification
  - age filtering
  - path building
  - safe move execution
  - logging
  - settings persistence
  - scheduler service
- unit tests for core behaviors

## Current limitation

Scheduled runs currently happen only while the app is running. Running unattended while the app is closed should be treated as a future enhancement using a `LaunchAgent` or helper.

## Good next steps

1. Add destination-folder security-scoped bookmarks for stronger sandbox compatibility.
2. Add a cancel option during active runs.
3. Add richer run history and summaries.
4. Add integration tests for cross-volume move fallback.
