# Desktop Cleaner

Desktop Cleaner is a macOS SwiftUI app that helps you clean up a cluttered Desktop without resorting to risky bulk moves or one-off scripts.

It scans the top level of `~/Desktop`, classifies files into useful categories, and moves them into dated folders with duplicate-safe handling, run logs, and a scheduler for recurring cleanup.

Desktop Cleaner is designed for people who want a cleaner workspace while still keeping control over where files go and how cleanup happens.

## Why it exists

Desktop folders tend to become catch-all spaces for screenshots, downloads, documents, and temporary files. Desktop Cleaner turns that mess into a repeatable workflow:

- categorize files consistently
- organize them into dated destinations
- avoid destructive rename and move behavior
- preserve visibility through logs and settings
- make cleanup repeatable instead of manual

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

## Platform

- current platform: `macOS`
- UI framework: `SwiftUI`
- packaging model: native macOS app via Swift Package Manager

This repository does not currently support Windows as-is. A Windows version would require a separate implementation or a future cross-platform redesign.

## Included assets

- `Assets/DesktopCleanerWrapperIcon.icns`
  - preserved from the existing macOS wrapper so the app has a reusable icon source for future packaging and release work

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
