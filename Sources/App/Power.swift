import Foundation
import IOKit.ps

/// Whether the Mac is on its charger and charging, from macOS's power source info.
struct PowerInfo: Equatable {
    var onAC: Bool
    var charging: Bool
    var percent: Int?

    /// nil on a Mac without a battery.
    static func read() -> PowerInfo? {
        let env = ProcessInfo.processInfo.environment
        // BREEZE_PRETEND_CHARGING=1 shows the charging look, for testing and snapshots.
        if env["BREEZE_PRETEND_CHARGING"] != nil { return PowerInfo(onAC: true, charging: true, percent: 64) }

        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let percent: Int? = {
                guard let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { return nil }
                return Int((Double(cur) / Double(max) * 100).rounded())
            }()
            return PowerInfo(onAC: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                             charging: d[kIOPSIsChargingKey] as? Bool ?? false,
                             percent: percent)
        }
        return nil
    }

    var symbol: String {
        if charging { return "battery.100percent.bolt" }
        return onAC ? "powerplug.fill" : "battery.75percent"
    }

    /// "Charging · 64%", "Plugged in · 80%" (held by a charge limit) or "On battery · 72%".
    var label: String {
        let state = charging ? "Charging" : onAC ? "Plugged in" : "On battery"
        return percent.map { "\(state) · \($0)%" } ?? state
    }
}
