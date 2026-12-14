import Foundation
import IOKit.ps

final class BatteryService: ObservableObject {
    enum Event {
        case pluggedIn(level: Int)
        case unplugged(level: Int)
        case low(level: Int)
    }

    @Published private(set) var level = 100
    @Published private(set) var isCharging = false
    @Published private(set) var isPluggedIn = false
    @Published private(set) var hasBattery = false

    /// Called when the charger is connected or removed, or the battery gets low.
    var onEvent: ((Event) -> Void)?

    private var timer: Timer?
    private var runLoopSource: CFRunLoopSource?
    private var started = false
    private var lastLowWarning = 101

    init() {
        update()
        started = true

        // Instant notifications when the power source changes.
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<BatteryService>.fromOpaque(ctx).takeUnretainedValue().update()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = source
        }

        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.update()
        }
    }

    func update() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }

        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let current = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let newLevel = max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : current
            let newPlugged = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let wasPlugged = isPluggedIn

            hasBattery = true
            level = newLevel
            isCharging = d[kIOPSIsChargingKey] as? Bool ?? false
            isPluggedIn = newPlugged

            guard started else { return }
            if newPlugged && !wasPlugged {
                lastLowWarning = 101
                onEvent?(.pluggedIn(level: newLevel))
            } else if !newPlugged && wasPlugged {
                onEvent?(.unplugged(level: newLevel))
            } else if !newPlugged {
                // Warn once at 20%, 10% and 5%.
                for threshold in [20, 10, 5] where newLevel <= threshold && lastLowWarning > threshold {
                    lastLowWarning = threshold
                    onEvent?(.low(level: newLevel))
                    break
                }
            }
            return
        }
        hasBattery = false
    }
}
