import Foundation

/// The sensor a preset watches to decide the fan speed.
enum SensorSource: String, Codable, CaseIterable, Identifiable {
    case battery, cpuMax, cpuAvg, gpu, ssd, hottest

    var id: String { rawValue }

    var label: String {
        switch self {
        case .battery: return "Battery"
        case .cpuMax: return "Hottest CPU"
        case .cpuAvg: return "Average CPU"
        case .gpu: return "GPU"
        case .ssd: return "SSD"
        case .hottest: return "Hottest of all"
        }
    }

    var symbol: String {
        switch self {
        case .battery: return "battery.75percent"
        case .cpuMax, .cpuAvg: return "cpu"
        case .gpu: return "square.stack.3d.up.fill"
        case .ssd: return "internaldrive"
        case .hottest: return "flame"
        }
    }
}

/// One rule: below `startTemp` macOS runs the fan; from `startTemp` the fan spins at `startRPM`
/// and rises in a straight line to full speed at `fullTemp`.
struct Preset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var source: SensorSource
    var startTemp: Double
    var fullTemp: Double
    var startRPM: Double
    var active: Bool
}

struct FanConfig: Codable, Equatable {
    /// Master switch. Off = macOS always runs the fan.
    var enabled = true
    /// The fan slows down only after the temperature drops this far below its peak.
    var hysteresis = 0.5
    /// When the CPU or GPU reaches this, the fan goes to full speed whatever the presets say.
    var failsafeTemp = 95.0
    /// When set, the fan is held at this RPM and presets are ignored (the safety limit still applies).
    var manualRPM: Double? = nil
    var presets: [Preset]

    static let initial = FanConfig(presets: [
        Preset(name: "Keep battery cool", source: .battery, startTemp: 33, fullTemp: 35, startRPM: 4500, active: true),
        Preset(name: "Heavy CPU work", source: .cpuMax, startTemp: 70, fullTemp: 90, startRPM: 3500, active: false),
        Preset(name: "Extreme heat", source: .hottest, startTemp: 80, fullTemp: 95, startRPM: 2500, active: false),
    ])
}

/// Written by the helper on every pass, read by the app.
struct FanStatus: Codable {
    var time: Date
    var manual: Bool
    var targetRPM: Double?
    /// Name of the preset in control, "Manual", or "Safety limit".
    var winner: String?
    var sourceTemp: Double?
    var error: String?
    var dryRun: Bool
}

enum BreezeFiles {
    static let configName = "config.json"
    static let statusName = "status.json"
    static let label = "local.breeze.helper"
    static let helperPath = "/Library/PrivilegedHelperTools/local.breeze.helper"
    static let plistPath = "/Library/LaunchDaemons/local.breeze.helper.plist"
    static let logPath = "/var/log/breeze.log"

    static func userDir() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Breeze", isDirectory: true)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()
}

/// The RPM a preset asks for at `temp`, or nil when macOS should run the fan.
func curveRPM(_ p: Preset, temp: Double, minRPM: Double, maxRPM: Double) -> Double? {
    guard temp >= p.startTemp else { return nil }
    if temp >= p.fullTemp || p.fullTemp <= p.startTemp { return maxRPM }
    let start = min(max(p.startRPM, minRPM), maxRPM)
    return start + (maxRPM - start) * (temp - p.startTemp) / (p.fullTemp - p.startTemp)
}

extension FanConfig {
    /// Clamp odd values (a hand-edited file, say) so the helper never does anything wild.
    func sanitized() -> FanConfig {
        var c = self
        c.hysteresis = min(max(c.hysteresis, 0), 5)
        c.failsafeTemp = min(max(c.failsafeTemp, 60), 105)
        c.manualRPM = c.manualRPM.map { min(max($0, 0), 10000) }
        c.presets = c.presets.map { p in
            var p = p
            p.startTemp = min(max(p.startTemp, 20), 105)
            p.fullTemp = min(max(p.fullTemp, p.startTemp), 110)
            p.startRPM = min(max(p.startRPM, 0), 10000)
            return p
        }
        return c
    }
}
