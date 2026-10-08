import Foundation
import CoreGraphics

struct SystemConditionSnapshot {
    let idleSeconds: TimeInterval
    let loadPercentPerCore: Int
    let residentMemoryMB: Int
}

final class SystemConditionMonitor: @unchecked Sendable {
    private let processorCount = max(ProcessInfo.processInfo.activeProcessorCount, 1)

    func snapshot() -> SystemConditionSnapshot {
        SystemConditionSnapshot(
            idleSeconds: idleSeconds(),
            loadPercentPerCore: loadPercentPerCore(),
            residentMemoryMB: ProcessMemory.residentMemoryMB()
        )
    }

    func scheduledRunDeferralReason(settings: AppSettings) -> String? {
        let snapshot = snapshot()

        if settings.requireUserIdleBeforeScheduledRun,
           snapshot.idleSeconds < TimeInterval(settings.minimumIdleSeconds) {
            return "user active (\(Int(snapshot.idleSeconds))s idle)"
        }

        if settings.deferWhenSystemBusy,
           snapshot.loadPercentPerCore > settings.maxLoadPercentPerCore {
            return "system load high (\(snapshot.loadPercentPerCore)% per core)"
        }

        return nil
    }

    func adaptiveDelay(settings: AppSettings) -> TimeInterval {
        let snapshot = snapshot()
        var delay: TimeInterval = 0

        if settings.deferWhenSystemBusy {
            if snapshot.loadPercentPerCore > settings.maxLoadPercentPerCore + 20 {
                delay = max(delay, 1.0)
            } else if snapshot.loadPercentPerCore > settings.maxLoadPercentPerCore {
                delay = max(delay, 0.35)
            }
        }

        if snapshot.residentMemoryMB > settings.maxResidentMemoryMB {
            delay = max(delay, 0.75)
        }

        return delay
    }

    private func idleSeconds() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .null)
    }

    private func loadPercentPerCore() -> Int {
        var loads = [Double](repeating: 0, count: 3)
        let samples = getloadavg(&loads, Int32(loads.count))
        guard samples > 0 else { return 0 }

        let normalized = (loads[0] / Double(processorCount)) * 100
        return max(0, Int(normalized.rounded()))
    }
}
