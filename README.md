# Desktop Cleaner

Desktop Cleaner is a macOS SwiftUI application that classifies top-level files from the current user's Desktop and organizes eligible files into category and date folders selected by the user.

## Screenshots

![Desktop Cleaner primary interface running with an isolated synthetic destination](docs/images/desktop-cleaner-ui.png)

*Desktop Cleaner — Security-conscious macOS file organization with execution monitoring, integrity verification, operational logging and rollback capabilities.*

The interface shown above is an authentic capture of an isolated demonstration build. Its destination is a disposable synthetic path; no personal files or production cleanup locations are shown.

## Implemented features

- Categories: Screenshots, Images, Documents, and Other.
- Per-category enablement, destination, and minimum-age settings.
- Destination layout: `Category/YYYY/M - MonthName`.
- Manual runs and daily scheduling while the application remains open.
- Live, dry-run, and benchmark execution modes.
- Cancellation, progress, run summaries, local history, and rollback records.
- Duplicate-name handling without overwriting an existing destination.

## Cleanup modes

- **Live** copies each eligible regular file, verifies the copy with SHA-256, revalidates source and destination identity, and removes the source only after those checks pass.
- **Dry Run** plans eligible operations but performs no file copies, moves, directory creation, or deletion. Simulated operations are reported separately from completed moves.
- **Benchmark** uses the same non-mutating operation path as dry-run and reports simulated operations separately.

Hidden files, directories, symbolic links, locked files, and transient Office files beginning with `~$` are skipped.

## Rollback and undo

When Safe Rollback is enabled, a live move first creates a private rollback archive and records SHA-256 plus filesystem identity for the archive and destination. The original source is removed only after the archive, destination, and source have been revalidated.

Automatic undo is conservative:

- A legacy record without verified identity metadata cannot be automatically undone.
- A modified or replaced destination is not deleted, even when its size or content matches the original.
- An occupied original source path is never overwritten.
- A missing destination may still be restored from a verified archive.
- Symlink path components, symlink files, non-regular files, and paths outside the managed rollback area are rejected.
- Failed or interrupted operations preserve recoverable copies for manual review.

Rollback is not a substitute for an independent backup. Hardware failure, loss of both source and rollback storage, permission changes, or manual changes to rollback data can prevent recovery.

## Destination validation

Routine validation during initialization, view appearance, refresh, and computed UI state is read-only. It does not create destination directories or probe files. A missing destination is reported as unavailable and is created only as part of an explicitly started live cleanup operation.

## Local logs and privacy

Run logs are stored locally under Desktop Cleaner's Application Support directory. The log directory is restricted to the current user (`0700`) and new log files use `0600` permissions.

Routine log events record category, status, counts, mode, timing, and resource summaries. They do not record source filenames or source/destination paths. Messages containing path-like or credential-related details are redacted. Rollback manifests retain source, archive, and destination paths because those values are required for recovery; manifests are local, use `0600` permissions, and must not be published.

## Test modes

`--self-test` and `--undo-test` create UUID-named fixtures only beneath `/private/tmp`. They use in-memory settings and temporary log/rollback locations. `--self-test` forces dry-run behavior; `--undo-test` moves and restores only its generated fixture. Neither mode reads existing rollback records or operates on the user's Desktop, Documents, Downloads, or configured production destinations.

## Build and test

```sh
swift build
swift test
```

The tests use disposable fixtures and cover classification, path construction, move behavior, dry-run accounting, cancellation, read-only validation, rollback identity checks, interrupted operations, symlink rejection, logging privacy, and test-mode isolation.

## Known limitations

- Scheduled cleanup runs only while the app is running; no LaunchAgent/helper is installed.
- Destination access uses paths rather than persistent security-scoped bookmarks.
- There is no atomic transaction spanning two filesystems. The implementation therefore preserves source and verified copies on uncertainty instead of trying to auto-clean partial operations.
- Rollback records intentionally contain recovery-critical paths and should be protected as sensitive local metadata.
- This review copy intentionally excludes application icon assets because their provenance and redistribution rights have not been established. Publication may use an owner-controlled replacement only after a separate rights review.
