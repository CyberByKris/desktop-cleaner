import XCTest
@testable import DesktopCleaner

@MainActor
final class ValidationSafetyTests: XCTestCase {
    func testPassiveValidationDoesNotCreateMissingDestination() throws {
        let fixture = try makeFixture(createDestination: false)

        fixture.viewModel.refresh()

        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.destination.path))
        XCTAssertGreaterThan(fixture.viewModel.failureCount, 0)
    }

    func testPassiveValidationDoesNotWriteIntoExistingDestination() throws {
        let fixture = try makeFixture(createDestination: true)
        let sentinel = fixture.destination.appendingPathComponent("sentinel.txt")
        let payload = Data("unchanged".utf8)
        try payload.write(to: sentinel)
        let before = try FileManager.default.contentsOfDirectory(atPath: fixture.destination.path).sorted()

        fixture.viewModel.refresh()
        _ = fixture.viewModel.blockingFailureCount(for: try fixture.settingsStore.load())
        _ = fixture.viewModel.liveRunBlockingMessage(for: try fixture.settingsStore.load())

        let after = try FileManager.default.contentsOfDirectory(atPath: fixture.destination.path).sorted()
        XCTAssertEqual(after, before)
        XCTAssertEqual(try Data(contentsOf: sentinel), payload)
    }

    private func makeFixture(
        createDestination: Bool
    ) throws -> (viewModel: ValidationViewModel, settingsStore: InMemorySettingsStore, destination: URL) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("DesktopCleaner-ValidationTests-\(UUID().uuidString)", isDirectory: true)
        let desktop = root.appendingPathComponent("Desktop", isDirectory: true)
        let destination = root.appendingPathComponent("Destination", isDirectory: true)
        try fm.createDirectory(at: desktop, withIntermediateDirectories: true)
        if createDestination {
            try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        }
        addTeardownBlock { try? fm.removeItem(at: root) }

        var settings = AppSettings.default
        var other = settings.category(.other) ?? CategorySettings(type: .other, enabled: true, destinationPath: "", daysOld: 0)
        other.enabled = true
        other.destinationPath = destination.path
        other.daysOld = 0
        settings.update(other)
        let settingsStore = InMemorySettingsStore(settings: settings)
        let viewModel = ValidationViewModel(
            settingsStore: settingsStore,
            systemConditionMonitor: SystemConditionMonitor(),
            rollbackManager: RollbackManager(rootDirectory: root.appendingPathComponent("rollback", isDirectory: true)),
            desktopDirectory: desktop
        )
        return (viewModel, settingsStore, destination)
    }
}
