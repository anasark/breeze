import Foundation

enum SensorGroup: String, CaseIterable, Identifiable {
    case cpu = "CPU"
    case gpu = "GPU"
    case battery = "Battery"
    case storage = "SSD"
    case power = "Power & ports"
    case soc = "Other chip sensors"
    case board = "Body & other"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .cpu: return "cpu"
        case .gpu: return "square.stack.3d.up.fill"
        case .battery: return "battery.75percent"
        case .storage: return "internaldrive"
        case .power: return "bolt.fill"
        case .soc: return "memorychip"
        case .board: return "laptopcomputer"
        }
    }
}

struct SensorReading: Identifiable, Hashable {
    let key: String
    let name: String
    let group: SensorGroup
    let value: Double
    var id: String { key }
}

struct FanInfo: Identifiable, Hashable {
    let index: Int
    let actual: Double
    let minRPM: Double
    let maxRPM: Double
    let target: Double
    let manual: Bool
    var id: Int { index }
}

/// The value of each preset source, derived from all sensors.
struct SourceTemps {
    private(set) var values: [SensorSource: Double] = [:]

    init(_ readings: [SensorReading]) {
        func vals(_ g: SensorGroup) -> [Double] { readings.filter { $0.group == g }.map(\.value) }
        let cpu = vals(.cpu), gpu = vals(.gpu), bat = vals(.battery), ssd = vals(.storage)
        values[.battery] = bat.max()
        values[.cpuMax] = cpu.max()
        values[.cpuAvg] = cpu.isEmpty ? nil : cpu.reduce(0, +) / Double(cpu.count)
        values[.gpu] = gpu.max()
        values[.ssd] = ssd.max()
        values[.hottest] = (cpu + gpu + bat + ssd).max()
    }

    subscript(_ s: SensorSource) -> Double? { values[s] }

    /// Hottest chip temperature, for the safety limit.
    var chipMax: Double? { [values[.cpuMax], values[.gpu]].compactMap { $0 }.max() }
}

/// Names and groups for SMC sensors. Mapped on an M5 MacBook Pro by loading the CPU and watching which sensors rise.
enum SensorCatalog {
    private static let known: [String: (String, SensorGroup)] = [
        "TB0T": ("Battery 1", .battery), "TB1T": ("Battery 2", .battery), "TB2T": ("Battery 3", .battery),
        "TH0x": ("SSD", .storage), "TH0A": ("SSD A", .storage), "TH0B": ("SSD B", .storage),
        "TW0P": ("Wi-Fi", .board), "TsOP": ("Trackpad", .board), "Ts1P": ("Trackpad actuator", .board),
        "TAOL": ("Ambient air", .board),
        "TCHP": ("Near charger", .power), "TPMP": ("Power manager", .power), "TPSP": ("Near power supply", .power),
        "TIOP": ("Thunderbolt", .power), "TMVR": ("Memory regulator", .power),
    ]

    /// (prefix, label, group), checked in order.
    private static let prefixes: [(String, String, SensorGroup)] = [
        ("Tp", "CPU core", .cpu), ("Te", "CPU core", .cpu),
        ("Tg", "GPU", .gpu),
        ("TB", "Battery", .battery), ("TH", "SSD", .storage),
        ("Ts0", "SoC", .soc), ("Ta0", "SoC", .soc), ("TPD", "Chip power", .soc), ("TRD", "Chip power", .soc),
        ("TfC", "Fabric", .soc), ("TV", "Regulator", .power),
    ]

    static func describe(_ keys: [String]) -> [String: (String, SensorGroup)] {
        var out: [String: (String, SensorGroup)] = [:]
        var counters: [String: Int] = [:]
        for k in keys {
            if let hit = known[k] { out[k] = hit; continue }
            if let (_, label, group) = prefixes.first(where: { k.hasPrefix($0.0) }) {
                counters[label, default: 0] += 1
                out[k] = ("\(label) \(counters[label]!)", group)
            } else {
                out[k] = ("Sensor \(k)", .board)
            }
        }
        return out
    }
}

final class SMCReader {
    let isOpen: Bool
    private(set) var tempKeys: [String] = []
    private var names: [String: (String, SensorGroup)] = [:]

    init() {
        isOpen = smc_open()
        guard isOpen else { return }
        tempKeys = Self.discoverTemperatureKeys()
        names = SensorCatalog.describe(tempKeys)
    }

    deinit { if isOpen { smc_close() } }

    private static func discoverTemperatureKeys() -> [String] {
        var keys: [String] = []
        var buf = [CChar](repeating: 0, count: 5)
        for i in 0..<smc_key_count() {
            guard smc_key_at(i, &buf) else { continue }
            let k = String(cString: buf)
            guard k.hasPrefix("T"), let v = readFloat(k), v > 15, v < 130 else { continue }
            keys.append(k)
        }
        return keys
    }

    static func readFloat(_ key: String) -> Double? {
        var f: Float = 0
        return smc_read_float(key, &f) ? Double(f) : nil
    }

    func temperatures() -> [SensorReading] {
        tempKeys.compactMap { k in
            guard let v = Self.readFloat(k), v > 15, v < 130, let (name, group) = names[k] else { return nil }
            return SensorReading(key: k, name: name, group: group, value: v)
        }
    }

    func fans() -> [FanInfo] {
        var n: UInt8 = 0
        guard smc_read_u8("FNum", &n) else { return [] }
        return (0..<Int(n)).map { i in
            var md: UInt8 = 0
            smc_read_u8("F\(i)md", &md)
            return FanInfo(index: i,
                           actual: Self.readFloat("F\(i)Ac") ?? 0,
                           minRPM: Self.readFloat("F\(i)Mn") ?? 0,
                           maxRPM: Self.readFloat("F\(i)Mx") ?? 0,
                           target: Self.readFloat("F\(i)Tg") ?? 0,
                           manual: md != 0)
        }
    }

    // Writing needs root.

    @discardableResult
    func setAuto(_ fans: [FanInfo]) -> Bool {
        fans.allSatisfy { smc_write_u8("F\($0.index)md", 0) }
    }

    @discardableResult
    func setRPM(_ rpm: Double, fans: [FanInfo]) -> Bool {
        fans.allSatisfy { f in
            let target = Float(min(max(rpm, f.minRPM), f.maxRPM))
            return smc_write_u8("F\(f.index)md", 1) && smc_write_float("F\(f.index)Tg", target)
        }
    }
}
