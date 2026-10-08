import Foundation

enum SchedulerFireDecision {
    case ran
    case deferred(minutes: Int)
}

final class SchedulerService {
    private var timer: Timer?
    private var settingsProvider: (() -> AppSettings)?
    private var onFire: (() -> SchedulerFireDecision)?

    func start(settingsProvider: @escaping () -> AppSettings, onFire: @escaping () -> SchedulerFireDecision) {
        self.settingsProvider = settingsProvider
        self.onFire = onFire
        scheduleNextDaily()
    }

    func reschedule() {
        scheduleNextDaily()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func nextRunDate(hour: Int, minute: Int, now: Date = Date()) -> Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: now)
        components.hour = max(0, min(23, hour))
        components.minute = max(0, min(59, minute))
        components.second = 0

        let today = Calendar.current.date(from: components) ?? now
        if today > now { return today }
        return Calendar.current.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86_400)
    }

    private func scheduleNextDaily() {
        guard let settingsProvider else { return }
        let settings = settingsProvider()
        let fireAt = nextRunDate(hour: settings.runHour, minute: settings.runMinute)
        schedule(after: max(1, fireAt.timeIntervalSinceNow))
    }

    private func scheduleDeferred(minutes: Int) {
        schedule(after: Double(max(1, minutes)) * 60)
    }

    private func schedule(after interval: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            self?.handleTimerFire()
        }
    }

    private func handleTimerFire() {
        guard let onFire else { return }

        switch onFire() {
        case .ran:
            scheduleNextDaily()
        case .deferred(let minutes):
            scheduleDeferred(minutes: minutes)
        }
    }
}
