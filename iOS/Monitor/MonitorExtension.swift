import DeviceActivity
import Foundation

/// iOS runs this with Fence closed and only a few megabytes of memory.
final class MonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        Shared.log.info("Woke for start of \(activity.rawValue, privacy: .public)")
        Enforcer.applySaved()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        Shared.log.info("Woke for end of \(activity.rawValue, privacy: .public)")
        Enforcer.applySaved()
    }
}
