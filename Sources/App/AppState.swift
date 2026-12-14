import AppKit
import Foundation
import Observation

enum ServiceState: Equatable {
    case notInstalled
    case running
    case dryRun
    case notResponding
    /// Installed helper differs from the one inside this copy of the app (the app was updated).
    case outdated
}

@Observable
final class AppState {
    var readings: [SensorReading] = []
    var fans: [FanInfo] = []
    var status: FanStatus?
    var service: ServiceState = .notInstalled
    var lastError: String?
    // View state lives here, not in @State: the Command Line Tools ship without the SwiftUI macro plugin.
    var editing: PresetDraft?
    var expandedGroups: Set<SensorGroup> = [.cpu, .battery, .storage, .power]
    /// Last manual RPM, reused when switching back to Manual.
    var lastManualRPM: Double = 4000

    // What the menu bar item shows next to the fan icon. Saved in UserDefaults; the helper never needs them.
    var menuShowTemp = UserDefaults.standard.object(forKey: "menuShowTemp") as? Bool ?? true {
        didSet { UserDefaults.standard.set(menuShowTemp, forKey: "menuShowTemp") }
    }
    var menuShowRPM = UserDefaults.standard.object(forKey: "menuShowRPM") as? Bool ?? false {
        didSet { UserDefaults.standard.set(menuShowRPM, forKey: "menuShowRPM") }
    }

    /// Text beside the menu bar icon: hottest of battery, CPU, GPU and SSD, and the RPM while the fan spins.
    var menuBarText: String {
        var parts: [String] = []
        if menuShowTemp, let t = sources[.hottest] { parts.append(String(format: "%.0f°", t)) }
        if menuShowRPM, let rpm = fan?.actual, rpm > 0 { parts.append("\(formatRPM(rpm)) rpm") }
        return parts.joined(separator: " · ")
    }
    var config: FanConfig { didSet { if config != oldValue { saveConfig() } } }

    @ObservationIgnored private let reader = SMCReader()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored let dir = BreezeFiles.userDir()

    var sources: SourceTemps { SourceTemps(readings) }
    var fan: FanInfo? { fans.first }

    init(startTimer: Bool = true) {
        let url = BreezeFiles.userDir().appendingPathComponent(BreezeFiles.configName)
        if let data = try? Data(contentsOf: url), let c = try? BreezeFiles.decoder.decode(FanConfig.self, from: data) {
            config = c
            if let m = c.manualRPM { lastManualRPM = m }
        } else {
            config = .initial
        }
        saveConfig()
        refresh()
        if startTimer {
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        }
    }

    func refresh() {
        readings = reader.temperatures()
        fans = reader.fans()
        let statusURL = dir.appendingPathComponent(BreezeFiles.statusName)
        status = (try? Data(contentsOf: statusURL)).flatMap { try? BreezeFiles.decoder.decode(FanStatus.self, from: $0) }
        let installed = FileManager.default.fileExists(atPath: BreezeFiles.plistPath)
        if installed, let bundled = Bundle.main.url(forResource: "breeze-helper", withExtension: nil),
           !FileManager.default.contentsEqual(atPath: bundled.path, andPath: BreezeFiles.helperPath) {
            service = .outdated
        } else if let s = status, Date().timeIntervalSince(s.time) < 10 {
            service = s.dryRun ? .dryRun : .running
        } else {
            service = installed ? .notResponding : .notInstalled
        }
    }

    private func saveConfig() {
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try BreezeFiles.encoder.encode(config).write(to: dir.appendingPathComponent(BreezeFiles.configName), options: .atomic)
        } catch {
            lastError = "Could not save settings: \(error.localizedDescription)"
        }
    }

    // MARK: - Install / remove the helper

    func installService() {
        guard let helper = Bundle.main.url(forResource: "breeze-helper", withExtension: nil) else {
            lastError = "breeze-helper is missing from the app bundle"
            return
        }
        let plist: [String: Any] = [
            "Label": BreezeFiles.label,
            "ProgramArguments": [BreezeFiles.helperPath, "--dir", dir.path],
            "RunAtLoad": true,
            "KeepAlive": true,
            "StandardOutPath": BreezeFiles.logPath,
            "StandardErrorPath": BreezeFiles.logPath,
        ]
        let tmpPlist = dir.appendingPathComponent("local.breeze.helper.plist")
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: tmpPlist, options: .atomic)
        } catch {
            lastError = "Could not prepare the helper: \(error.localizedDescription)"
            return
        }
        runAsAdmin([
            "launchctl bootout system/\(BreezeFiles.label) 2>/dev/null; true",
            "mkdir -p /Library/PrivilegedHelperTools",
            "cp \(q(helper.path)) \(q(BreezeFiles.helperPath))",
            "chown root:wheel \(q(BreezeFiles.helperPath))",
            "chmod 755 \(q(BreezeFiles.helperPath))",
            "cp \(q(tmpPlist.path)) \(q(BreezeFiles.plistPath))",
            "chown root:wheel \(q(BreezeFiles.plistPath))",
            "chmod 644 \(q(BreezeFiles.plistPath))",
            "launchctl bootstrap system \(q(BreezeFiles.plistPath))",
        ])
        try? FileManager.default.removeItem(at: tmpPlist)
    }

    func uninstallService() {
        runAsAdmin([
            "launchctl bootout system/\(BreezeFiles.label) 2>/dev/null; true",
            "\(q(BreezeFiles.helperPath)) --auto 2>/dev/null; true",
            "rm -f \(q(BreezeFiles.plistPath)) \(q(BreezeFiles.helperPath))",
        ])
    }

    private func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// One macOS password prompt for all the commands.
    private func runAsAdmin(_ commands: [String]) {
        let shell = commands.joined(separator: " && ")
        let escaped = shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var err: NSDictionary?
        NSAppleScript(source: "do shell script \"\(escaped)\" with administrator privileges")?.executeAndReturnError(&err)
        if let err, (err[NSAppleScript.errorNumber] as? Int) != -128 {
            lastError = (err[NSAppleScript.errorMessage] as? String) ?? "The command failed"
        } else {
            lastError = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.refresh() }
    }

    // MARK: - Preset

    func addPreset() -> Preset {
        let p = Preset(name: "New preset", source: .battery, startTemp: 34, fullTemp: 38, startRPM: 3500, active: false)
        config.presets.append(p)
        return p
    }

    func delete(_ id: UUID) { config.presets.removeAll { $0.id == id } }

    func binding(for id: UUID) -> Preset? { config.presets.first { $0.id == id } }

    func update(_ p: Preset) {
        guard let i = config.presets.firstIndex(where: { $0.id == p.id }) else { return }
        config.presets[i] = p
    }

    /// A short line on what is running the fan right now.
    var controlSummary: String {
        switch service {
        case .notInstalled: return "Fan control is not enabled yet, macOS runs the fan"
        case .notResponding: return "The helper is not responding"
        case .outdated: return "Breeze was updated, the helper needs updating too"
        case .running, .dryRun:
            if let s = status, s.manual, let w = s.winner {
                switch w {
                case "Manual": return "Manual, held at \(formatRPM(s.targetRPM ?? 0)) RPM"
                case "Easing off": return "Slowing down gently, then back to macOS"
                case "Safety limit": return "Safety limit, full speed"
                default: return "Preset: \(w)"
                }
            }
            return config.enabled ? "macOS, no preset has kicked in yet" : "Auto mode, macOS runs the fan"
        }
    }
}
