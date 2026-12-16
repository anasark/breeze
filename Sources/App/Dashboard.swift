import AppKit
import SwiftUI

struct DashboardView: View {
    @Environment(AppState.self) private var state
    var animated = true

    var scrollable = true

    var body: some View {
        if scrollable {
            // A 28 pt band for the window buttons, so content never scrolls under them.
            VStack(spacing: 0) {
                Color.clear.frame(height: 28)
                ScrollView { content }
            }
            .background(Theme.bg)
            .ignoresSafeArea(.container, edges: .top)
            .modifier(EditorSheet())
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
                guard let window = note.object as? NSWindow, window.identifier?.rawValue.hasPrefix("main") == true else { return }
                state.dashboardVisible = window.occlusionState.contains(.visible)
            }
        } else {
            content.background(Theme.bg)
        }
    }

    private var animating: Bool { animated && state.dashboardVisible }

    private var content: some View {
            VStack(alignment: .leading, spacing: 18) {
                header
                HStack(alignment: .top, spacing: 18) {
                    if state.noFan {
                        NoFanCard().frame(width: 300)
                    } else {
                        FanHero(animated: animating).frame(width: 300)
                    }
                    VStack(spacing: 18) {
                        HeatSources(animated: animating)
                        if !state.noFan { PresetsSection() }
                    }
                }
                AllSensors()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .padding(.top, scrollable ? 6 : 24)
    }

    private var header: some View {
        HStack(spacing: 14) {
            AppLogo().frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text("Breeze").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(Theme.text)
                Text("Your fan, your temperatures").font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
            Spacer()
            SupportMenu(label: SupportPill())
            ServiceControl()
        }
    }
}

struct EditorSheet: ViewModifier {
    @Environment(AppState.self) private var state

    func body(content: Content) -> some View {
        content.sheet(item: Bindable(state).editing) { p in
            PresetEditor(draft: p) { state.editing = nil }
                .environment(state)
        }
    }
}

struct AppLogo: View {
    var body: some View {
        if let icon = NSImage(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/AppIcon.icns")) {
            Image(nsImage: icon).resizable().interpolation(.high)
        } else {
            RoundedRectangle(cornerRadius: 10).fill(Theme.accent)
        }
    }
}

struct ServiceControl: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 8) {
            if state.noFan {
                Pill(text: "No fan in this Mac", color: Theme.muted)
            } else {
                switch state.service {
                case .running:
                    Pill(text: "Fan control on", color: Color(hex: 0x3DD6A0))
                case .dryRun:
                    Pill(text: "Dry run (not writing)", color: Color(hex: 0xF2C94C))
                case .notResponding:
                    Pill(text: "Helper not responding", color: Color(hex: 0xFF4D5E))
                    Button("Reinstall") { state.installService() }
                case .outdated:
                    Pill(text: "Helper out of date", color: Color(hex: 0xF2C94C))
                    Button("Update helper") { state.installService() }
                        .buttonStyle(.borderedProminent).tint(Theme.accent)
                case .notInstalled:
                    Pill(text: "Fan control off", color: Color(hex: 0xFF8A4C))
                    Button("Enable fan control") { state.installService() }
                        .buttonStyle(.borderedProminent).tint(Theme.accent)
            }
            }
            Menu {
                MenuBarToggles()
                if state.service != .notInstalled && !state.noFan {
                    Section("Helper") {
                        Button("Reinstall helper") { state.installService() }
                        Button("Remove helper (fan back to macOS)", role: .destructive) { state.uninstallService() }
                    }
                }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton).fixedSize()
        }
        .help(state.lastError ?? "")
    }
}

// MARK: - Fan

struct FanHero: View {
    @Environment(AppState.self) private var state
    var animated = true

    var body: some View {
        let fan = state.fan
        let rpm = fan?.actual ?? 0
        let maxRPM = fan?.maxRPM ?? 6000
        Card(padding: 22) {
            VStack(spacing: 18) {
                HStack {
                    Text("Fan").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                    Spacer()
                    if let fan {
                        Pill(text: fan.manual ? "Controlled" : "macOS", color: fan.manual ? Theme.accent : Theme.muted)
                    }
                }
                ZStack {
                    FanRing(rpm: rpm, maxRPM: maxRPM, animated: animated)
                    VStack(spacing: 6) {
                        FanBlades(rpm: rpm, color: Theme.temp(30 + rpm / maxRPM * 60), animated: animated)
                            .frame(width: 64, height: 64)
                        Text(formatRPM(rpm))
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                            .contentTransition(.numericText())
                        Text("RPM").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(Theme.faint)
                    }
                    .offset(y: 8)
                }
                .frame(width: 220, height: 220)

                HStack {
                    stat("Min", fan.map { formatRPM($0.minRPM) } ?? "–")
                    Spacer()
                    stat("Target", fan.map { formatRPM($0.target) } ?? "–")
                    Spacer()
                    stat("Max", fan.map { formatRPM($0.maxRPM) } ?? "–")
                }

                VStack(alignment: .leading, spacing: 10) {
                    ModeControl()
                    if state.mode == .manual { ManualRPMControl() }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("IN CONTROL NOW").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(Theme.faint)
                    HStack(spacing: 8) {
                        Image(systemName: state.status?.manual == true ? "slider.horizontal.3" : "apple.logo")
                            .foregroundStyle(state.status?.manual == true ? Theme.accent : Theme.muted)
                        Text(state.controlSummary)
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let t = state.status?.sourceTemp, state.status?.manual == true {
                            Text(formatTemp(t)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.temp(t))
                        }
                    }
                    .padding(12)
                    .background(Theme.cardHi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    if let e = state.status?.error ?? state.lastError {
                        Text(e).font(.system(size: 11)).foregroundStyle(Color(hex: 0xFF8A4C))
                    }
                }
            }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.text)
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.faint)
        }
    }
}

// MARK: - Main heat sources

struct HeatSources: View {
    @Environment(AppState.self) private var state
    var animated = true

    var body: some View {
        let s = state.sources
        HStack(spacing: 12) {
            ForEach(state.heatTiles, id: \.self) { t in
                switch t {
                case .battery:
                    if let p = state.power, p.charging {
                        ChargingPulse(active: animated) { phase in
                            tile(t, s[.battery], p.label, symbol: p.symbol, charging: phase)
                        }
                    } else {
                        tile(t, s[.battery], state.power.map(\.label), symbol: state.power?.symbol ?? t.symbol)
                    }
                case .cpu:
                    tile(t, s[.cpuMax], s[.cpuAvg].map { "average \(formatTemp($0))" })
                case .gpu:
                    tile(t, s[.gpu], s[.gpu] == nil ? "Not reported on this Mac" : nil)
                case .ssd:
                    tile(t, s[.ssd], nil)
                }
            }
        }
    }

    /// `charging` is the animation phase (0...1) while the battery charges, nil otherwise.
    private func tile(_ t: HeatTile, _ value: Double?, _ sub: String?, symbol: String? = nil, charging: Double? = nil) -> some View {
        let color = value.map(Theme.temp) ?? Theme.faint
        let pulse = charging.map { 0.5 + 0.5 * sin($0 * 2 * .pi) } ?? 0
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: symbol ?? t.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(charging == nil ? color : Theme.charge)
                        .opacity(charging == nil ? 1 : 0.55 + 0.45 * pulse)
                    Text(t.name).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.muted)
                }
                Text(formatTemp(value))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(value == nil ? Theme.faint : Theme.text)
                TempBar(value: value ?? 20, sweep: charging)
                Text(sub ?? " ")
                    .font(.system(size: 11, weight: charging == nil ? .regular : .medium))
                    .foregroundStyle(charging == nil ? Theme.faint : Theme.charge)
                    .lineLimit(1)
            }
        }
        .overlay {
            if charging != nil {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.charge.opacity(0.25 + 0.35 * pulse), lineWidth: 1)
            }
        }
        .shadow(color: Theme.charge.opacity(charging == nil ? 0 : 0.18 * pulse), radius: 14)
    }
}

// MARK: - All sensors

struct AllSensors: View {
    @Environment(AppState.self) private var state

    private static let columns: [[SensorGroup]] = [
        [.cpu, .gpu],
        [.power, .storage],
        [.battery, .soc, .board],
    ]

    var body: some View {
        let groups = SensorGroup.allCases.compactMap { g -> (SensorGroup, [SensorReading])? in
            let r = state.readings.filter { $0.group == g }
            return r.isEmpty ? nil : (g, r)
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(title: "All temperature sensors", detail: "\(state.readings.count) sensors")
                let allOpen = groups.allSatisfy { state.expandedGroups.contains($0.0) }
                Button(allOpen ? "Collapse all" : "Expand all") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        state.expandedGroups = allOpen ? [] : Set(groups.map(\.0))
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.accent)
            }
            // Three columns stacked on their own, so short cards never wait for a tall neighbour.
            HStack(alignment: .top, spacing: 14) {
                ForEach(Array(Self.columns.enumerated()), id: \.offset) { _, column in
                    VStack(spacing: 14) {
                        ForEach(groups.filter { column.contains($0.0) }, id: \.0) { group, readings in
                            groupCard(group, readings)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        }
    }

    private func groupCard(_ g: SensorGroup, _ r: [SensorReading]) -> some View {
        let isOpen = state.expandedGroups.contains(g)
        let hottest = r.map(\.value).max() ?? 0
        let avg = r.map(\.value).reduce(0, +) / Double(max(r.count, 1))
        return Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if isOpen { state.expandedGroups.remove(g) } else { state.expandedGroups.insert(g) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: g.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.temp(hottest))
                            .frame(width: 24, height: 24)
                            .background(Theme.temp(hottest).opacity(0.13), in: RoundedRectangle(cornerRadius: 7))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(g.rawValue).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                            Text("\(r.count) sensors · average \(formatTemp(avg))").font(.system(size: 11)).foregroundStyle(Theme.faint)
                        }
                        Spacer()
                        Text(formatTemp(hottest)).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Theme.temp(hottest))
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.faint)
                            .rotationEffect(.degrees(isOpen ? 0 : -90))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isOpen {
                    VStack(spacing: 7) {
                        ForEach(r.sorted { $0.value > $1.value }) { s in
                            HStack(spacing: 8) {
                                Text(s.name).font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(1)
                                Text(s.key).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.faint)
                                Spacer(minLength: 6)
                                TempBar(value: s.value).frame(width: 60)
                                Text(String(format: "%.1f°", s.value))
                                    .font(.system(size: 12, weight: .medium, design: .rounded)).monospacedDigit()
                                    .foregroundStyle(Theme.text).frame(width: 44, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Takes the fan card's place on Macs without a fan, such as every MacBook Air.
struct NoFanCard: View {
    var body: some View {
        Card(padding: 22) {
            VStack(spacing: 16) {
                HStack {
                    Text("Fan").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                    Spacer()
                    Pill(text: "None", color: Theme.muted)
                }
                ZStack {
                    Circle().stroke(Theme.faint.opacity(0.35), style: StrokeStyle(lineWidth: 10, dash: [3, 7]))
                    FanBlades(rpm: 0, color: Theme.faint, animated: false).frame(width: 64, height: 64)
                }
                .frame(width: 180, height: 180)
                Text("No fan in this Mac")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text)
                Text("MacBook Air and other fanless Macs cool down by slowing the chip, not with a fan, so there is nothing for Breeze to control. The temperatures still work.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
