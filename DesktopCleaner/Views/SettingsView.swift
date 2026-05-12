import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section("Schedule") {
                HStack {
                    Stepper("Hour: \(viewModel.settings.runHour)", value: $viewModel.settings.runHour, in: 0...23)
                    Stepper("Minute: \(viewModel.settings.runMinute)", value: $viewModel.settings.runMinute, in: 0...59)
                }
            }

            Section("Categories") {
                ForEach(CategoryType.allCases) { type in
                    CategorySettingsRow(
                        category: type,
                        settings: viewModel.binding(for: type),
                        chooseFolder: { viewModel.chooseFolder(for: type) }
                    )
                }
            }

            if let error = viewModel.errorMessage {
                Text(error)
                    .foregroundStyle(.red)
            }

            Button("Save") {
                viewModel.save()
            }
        }
        .padding(16)
        .frame(minWidth: 720)
    }
}

private struct CategorySettingsRow: View {
    let category: CategoryType
    @Binding var settings: CategorySettings
    let chooseFolder: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(category.folderName, isOn: $settings.enabled)

            HStack {
                TextField("Destination", text: $settings.destinationPath)
                Button("Choose...") { chooseFolder() }
            }

            Stepper("Days Old: \(settings.daysOld)", value: $settings.daysOld, in: 0...3650)
        }
        .padding(.vertical, 4)
    }
}
