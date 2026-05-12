import Foundation

final class SchedulerService {
    private var timer: Timer?

    func start(settingsProvider: @escaping () -> AppSettings, onFire: @escaping () -> Void) {
        scheduleNext(settingsProvider: settingsProvider, onFire: onFire)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func scheduleNext(settingsProvider: @escaping () -> AppSettings, onFire: @escaping () -> Void) {
        timer?.invalidate()

        let settings = settingsProvider()
        let fireAt = nextRunDate(hour: settings.runHour, minute: settings.runMinute)
        let interval = max(1, fireAt.timeIntervalSinceNow)

        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            onFire()
            self?.scheduleNext(settingsProvider: settingsProvider, onFire: onFire)
        }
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
}
