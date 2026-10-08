import AppKit
import Foundation
import SwiftUI

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var settings: AppSettings = .default
    @Published var errorMessage: String?

    private let settingsStore: SettingsStore
    private let onSave: (() -> Void)?

    init(settingsStore: SettingsStore, onSave: (() -> Void)? = nil) {
        self.settingsStore = settingsStore
        self.onSave = onSave
        load()
    }

    func load() {
        do {
            settings = try settingsStore.load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func save() {
        do {
            try settingsStore.save(settings)
            errorMessage = nil
            onSave?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func chooseFolder(for category: CategoryType) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Select"

        guard panel.runModal() == .OK, let url = panel.url,
              var existing = settings.category(category) else { return }

        existing.destinationPath = url.path
        settings.update(existing)
    }

    func binding(for category: CategoryType) -> Binding<CategorySettings> {
        Binding(
            get: { self.settings.category(category) ?? CategorySettings(type: category, enabled: false, destinationPath: "", daysOld: 0) },
            set: { self.settings.update($0) }
        )
    }
}
