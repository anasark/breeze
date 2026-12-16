// breeze-helper: background helper (runs as root) that sets the fan speed from config.json.
//
//   breeze-helper --dir <config folder>  [--interval 2] [--dry-run]
//   breeze-helper --auto                   hand the fan back to macOS and exit

import Foundation

var stopRequested: sig_atomic_t = 0
for s in [SIGTERM, SIGINT, SIGHUP] { signal(s, { _ in stopRequested = 1 }) }
setvbuf(stdout, nil, _IOLBF, 0)

func log(_ msg: String) {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    print("\(f.string(from: Date()))  \(msg)")
}

var args = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let reader = SMCReader()
guard reader.isOpen else { log("cannot open AppleSMC"); exit(1) }

if args.contains("--auto") {
    exit(reader.setAuto(reader.fans()) ? 0 : 1)
}

guard let dirPath = option("--dir") else {
    FileHandle.standardError.write("usage: breeze-helper --dir <folder> [--interval 2] [--dry-run]\n".data(using: .utf8)!)
    exit(2)
}
let dir = URL(fileURLWithPath: dirPath, isDirectory: true)
let configURL = dir.appendingPathComponent(BreezeFiles.configName)
let statusURL = dir.appendingPathComponent(BreezeFiles.statusName)
let interval = max(1, Double(option("--interval") ?? "2") ?? 2)
let dryRun = args.contains("--dry-run")

if !dryRun && geteuid() != 0 { log("needs root, or use --dry-run"); exit(1) }

func loadConfig() -> FanConfig? {
    guard let data = try? Data(contentsOf: configURL) else { return nil }
    return (try? BreezeFiles.decoder.decode(FanConfig.self, from: data))?.sanitized()
}

func writeStatus(_ s: FanStatus) {
    guard let data = try? BreezeFiles.encoder.encode(s) else { return }
    if (try? data.write(to: statusURL, options: .atomic)) != nil {
        chmod(statusURL.path, 0o644)
    }
}

log("started\(dryRun ? " (dry run)" : ""), config: \(configURL.path), \(reader.tempKeys.count) temperature sensors")

/// Effective temperature per preset: rises at once, falls only past the hysteresis.
var effective: [UUID: Double] = [:]
var lastDecision = ""
var wasManual: Bool? = nil

/// Speed changes are spread over a few seconds so the fan never jumps.
/// Rising is quicker than falling: heat matters more than a slow wind-down.
enum Ramp {
    static let upPerSecond = 600.0       // min to max on an M5 in about 7 s
    static let downPerSecond = 250.0     // max back to min in about 17 s
    static let safetyPerSecond = 3000.0  // the safety limit still reaches max in about 1.5 s
    static let tick = 0.5                // seconds between steps while ramping

    static func step(from current: Double, to goal: Double, seconds: Double, urgent: Bool) -> Double {
        if goal > current {
            return min(goal, current + (urgent ? safetyPerSecond : upPerSecond) * seconds)
        }
        return max(goal, current - downPerSecond * seconds)
    }
}
/// The speed Breeze last asked for, or nil while macOS runs the fan.
var commanded: Double? = nil
var lastTick = Date()

while stopRequested == 0 {
    let fans = reader.fans()
    let temps = SourceTemps(reader.temperatures())
    var error: String? = nil

    var best: (rpm: Double, name: String, temp: Double?)? = nil
    let config = loadConfig()
    if config == nil { error = "config.json is missing or invalid, fan left on automatic" }

    if let config, config.enabled, let manual = config.manualRPM {
        best = (manual, "Manual", nil)
        effective.removeAll()
    } else if let config, config.enabled, let fan = fans.first {
        for p in config.presets {
            guard p.active, let t = temps[p.source] else { effective[p.id] = nil; continue }
            var e = effective[p.id] ?? t
            if t >= e { e = t } else if t < e - config.hysteresis { e = t + config.hysteresis }
            effective[p.id] = e
            if let rpm = curveRPM(p, temp: e, minRPM: fan.minRPM, maxRPM: fan.maxRPM), rpm > (best?.rpm ?? -1) {
                best = (rpm, p.name, t)
            }
        }
    }
    // No fan (every MacBook Air): nothing to set, macOS keeps the chip cool by slowing it down.
    if fans.isEmpty {
        best = nil
        if lastDecision != "nofan" { log("this Mac has no fan, nothing to control"); lastDecision = "nofan" }
    }
    // The safety limit applies even when control is switched off.
    if let chip = temps.chipMax, chip >= (config?.failsafeTemp ?? 95), let maxRPM = fans.map(\.maxRPM).max() {
        best = (maxRPM, "Safety limit", chip)
    }

    let now = Date()
    // Capped so the first step after a quiet spell stays small.
    let elapsed = min(now.timeIntervalSince(lastTick), Ramp.tick * 1.5)
    lastTick = now
    var ramping = false

    if let b = best {
        let goal = (b.rpm / 50).rounded() * 50
        let decision = "\(b.name) → \(Int(goal)) RPM"
        if decision != lastDecision {
            log((b.temp.map { String(format: "%.1f°C, ", $0) } ?? "") + decision)
            lastDecision = decision
        }
        // Take over from where the fan is now, never below its minimum.
        let floor = fans.map(\.minRPM).max() ?? 0
        let start = commanded ?? max(fans.map(\.actual).max() ?? floor, floor)
        let next = Ramp.step(from: start, to: goal, seconds: elapsed, urgent: b.name == "Safety limit")
        commanded = next
        ramping = next != goal
        if !dryRun && !reader.setRPM(next, fans: fans) { error = "could not write to the SMC" }
        wasManual = true
        writeStatus(FanStatus(time: now, manual: true, targetRPM: goal, winner: b.name, sourceTemp: b.temp, error: error, dryRun: dryRun))
    } else if let current = commanded, let floor = fans.map(\.minRPM).max(), current > floor {
        // Ease down to the minimum before handing back, so the fan does not stop dead.
        if lastDecision != "easing" { log("easing back to automatic"); lastDecision = "easing" }
        let next = Ramp.step(from: current, to: floor, seconds: elapsed, urgent: false)
        commanded = next
        ramping = true
        if !dryRun && !reader.setRPM(next, fans: fans) { error = "could not write to the SMC" }
        writeStatus(FanStatus(time: now, manual: true, targetRPM: floor, winner: "Easing off", sourceTemp: nil, error: error, dryRun: dryRun))
    } else {
        commanded = nil
        if lastDecision != "auto" && !fans.isEmpty { log("fan automatic"); lastDecision = "auto" }
        if wasManual != false {
            if !dryRun && !reader.setAuto(fans) { error = "could not write to the SMC" }
            wasManual = false
        }
        writeStatus(FanStatus(time: now, manual: false, targetRPM: nil, winner: nil, sourceTemp: nil, error: error, dryRun: dryRun))
    }

    if dryRun && ramping, let c = commanded { log(String(format: "  ramp %.0f RPM", c)) }
    let pause = ramping ? Ramp.tick : interval
    var slept = 0.0
    while slept < pause && stopRequested == 0 { usleep(250_000); slept += 0.25 }
}

if !dryRun { reader.setAuto(reader.fans()) }
try? FileManager.default.removeItem(at: statusURL)
log("stopped, fan back to automatic")
