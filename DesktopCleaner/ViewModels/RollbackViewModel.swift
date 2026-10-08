import Foundation

@MainActor
final class RollbackViewModel: ObservableObject {
    @Published var entries: [RollbackEntry] = []
    @Published var selectedEntryID: RollbackEntry.ID?
    @Published var statusMessage: String?
    @Published var errorMessage: String?

    private let rollbackManager: RollbackManager

    init(rollbackManager: RollbackManager) {
        self.rollbackManager = rollbackManager
        load()
    }

    var selectedEntry: RollbackEntry? {
        entries.first(where: { $0.id == selectedEntryID })
    }

    func load() {
        entries = rollbackManager.listEntries()
        if selectedEntry == nil {
            selectedEntryID = entries.first?.id
        }
        if entries.isEmpty {
            statusMessage = "No rollback entries available."
        } else {
            statusMessage = nil
        }
    }

    func restoreSelected() {
        guard let entry = selectedEntry else { return }

        do {
            _ = try rollbackManager.restoreCopy(entry: entry)
            statusMessage = "Restored a verified copy of \(entry.fileName)."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func undoSelectedMove() {
        guard let entry = selectedEntry else { return }
        guard entry.isVerifiedForUndo else {
            errorMessage = "This rollback record predates verified identity metadata and cannot be undone automatically."
            return
        }

        do {
            let result = try rollbackManager.undoMove(entry: entry)
            if let warning = result.warning {
                statusMessage = warning
            } else if result.destinationWasMissing && result.rollbackCleanedUp {
                statusMessage = "Undo restored \(entry.fileName); the organized copy was already missing."
            } else if result.removedDestination && result.rollbackCleanedUp {
                statusMessage = "Undo completed after SHA-256 and file-identity verification."
            } else {
                statusMessage = "The source was restored, but rollback cleanup needs manual review."
            }
            errorMessage = nil
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
