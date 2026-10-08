import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Settings")
                .font(.title3)

            ScrollView {
                Form {
                    Section("Schedule") {
                        HStack {
                            Stepper("Hour: \(viewModel.settings.runHour)", value: $viewModel.settings.runHour, in: 0...23)
                            Stepper("Minute: \(viewModel.settings.runMinute)", value: $viewModel.settings.runMinute, in: 0...59)
                        }
                    }

                    Section("Safety") {
                        Toggle("Dry Run", isOn: $viewModel.settings.dryRunEnabled)
                        Toggle("Benchmark Mode", isOn: $viewModel.settings.benchmarkModeEnabled)
                        Toggle("Safe Rollback Vault", isOn: $viewModel.settings.safeRollbackEnabled)
                        Stepper("Rollback Retention Days: \(viewModel.settings.rollbackRetentionDays)", value: $viewModel.settings.rollbackRetentionDays, in: 1...90)
                        Toggle("Require Idle Before Scheduled Run", isOn: $viewModel.settings.requireUserIdleBeforeScheduledRun)
                        Stepper("Minimum Idle Seconds: \(viewModel.settings.minimumIdleSeconds)", value: $viewModel.settings.minimumIdleSeconds, in: 30...3600, step: 30)
                        Toggle("Defer When System Busy", isOn: $viewModel.settings.deferWhenSystemBusy)
                        Stepper("Retry Delay Minutes: \(viewModel.settings.deferredRunMinutes)", value: $viewModel.settings.deferredRunMinutes, in: 1...120)
                        Stepper("Max Load Per Core: \(viewModel.settings.maxLoadPercentPerCore)%", value: $viewModel.settings.maxLoadPercentPerCore, in: 20...200, step: 5)
                        Stepper("Max App RAM: \(viewModel.settings.maxResidentMemoryMB) MB", value: $viewModel.settings.maxResidentMemoryMB, in: 128...4096, step: 64)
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
                }
            }

            HStack {
                Button("Save") {
                    viewModel.save()
                }
                Button("Close") {
                    dismiss()
                }
                Spacer()
            }
        }
        .padding(16)
        .frame(minWidth: 760, minHeight: 620)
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
