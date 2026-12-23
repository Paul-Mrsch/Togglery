import Foundation
import IOKit.ps
import ToggleryCore

enum Power {
    static func settings() async -> PowerSettings? {
        (try? await Shell.run("/usr/bin/pmset", ["-g", "custom"])).map { PowerSettings(pmset: $0) }
    }

    /// Nil on a Mac without a battery.
    static var battery: BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let level = values[kIOPSCurrentCapacityKey] as? Int else { continue }
            return BatteryStatus(level: level, isOnBattery: values[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue)
        }
        return nil
    }

    static var currentSource: PowerSource { battery?.isOnBattery == true ? .battery : .adapter }
}
