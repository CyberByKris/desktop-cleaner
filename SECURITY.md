# Security Policy

Desktop Cleaner performs filesystem operations and should be treated as safety-sensitive software.

## Supported scope

This review copy is a local macOS application. It does not expose a network service or collect credentials. Report suspected unsafe file deletion, rollback identity bypass, path traversal, symlink handling, privacy leakage, or test-mode isolation failure through GitHub private vulnerability reporting if the repository enables it.

Do not include private paths, filenames, rollback manifests, credentials, or user files in a public report. Provide the smallest synthetic reproduction possible.

## Safety expectations

- Use dry-run before a live cleanup.
- Maintain an independent backup; rollback storage is not a backup.
- Never run development tests against real Desktop, Documents, Downloads, or production destinations.
- Treat rollback manifests as sensitive local recovery metadata.
- Do not bypass source/destination identity, containment, symlink, collision, or integrity checks.

No software warranty or recovery guarantee is implied.
