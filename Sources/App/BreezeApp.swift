import AppKit
import SwiftUI

@main
enum Main {
    static func main() {
        // `Breeze --snapshot out.png [menu.png]` renders the views to PNG and exits (for checking the layout).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            MainActor.assumeIsolated { Snapshot.render(to: args[i + 1], menu: i + 2 < args.count ? args[i + 2] : nil) }
            return
        }
        BreezeApp.main()
    }
}

struct BreezeApp: App {
    private let state = AppState()

    var body: some Scene {
        Window("Breeze", id: "main") {
            DashboardView()
                .environment(state)
                .frame(minWidth: 1000, minHeight: 680)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 820)

        MenuBarExtra {
            MenuPanel().environment(state).preferredColorScheme(.dark)
        } label: {
            MenuLabel(state: state)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuLabel: View {
    var state: AppState

    var body: some View {
        // A menu bar label shows one image and one text, so everything goes into a single string.
        let text = state.menuBarText
        HStack(spacing: 3) {
            Image(systemName: state.fan?.manual == true ? "fan.fill" : "fan")
            if !text.isEmpty { Text(text).monospacedDigit() }
        }
    }
}

struct MenuPanel: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow
    var animated = true

    var body: some View {
        let fan = state.fan
        let s = state.sources
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    FanRing(rpm: fan?.actual ?? 0, maxRPM: fan?.maxRPM ?? 6000, lineWidth: 7, animated: animated)
                    FanBlades(rpm: fan?.actual ?? 0, color: state.noFan ? Theme.faint : Theme.accent, animated: animated).frame(width: 30, height: 30)
                }
                .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(state.noFan ? "No fan" : formatRPM(fan?.actual ?? 0)).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                        if !state.noFan {
                            Text("RPM").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.faint)
                        }
                    }
                    .foregroundStyle(Theme.text)
                    Text(state.controlSummary).font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 8) {
                ForEach(state.heatTiles, id: \.self) { t in
                    if t == .battery, let p = state.power {
                        mini(t.name, p.symbol, s[t.source], symbolColor: p.charging ? Theme.charge : nil)
                    } else {
                        mini(t.name, t.symbol, s[t.source])
                    }
                }
            }

            if !state.noFan {
                ModeControl(compact: true)
                if state.mode == .manual {
                    ManualRPMControl()
                        .padding(12)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("PRESETS").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(Theme.faint)
                    ForEach(state.config.presets) { p in
                        HStack(spacing: 8) {
                            Image(systemName: p.source.symbol).font(.system(size: 11)).foregroundStyle(Theme.muted).frame(width: 16)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text)
                                Text("\(formatTemp(p.startTemp))–\(formatTemp(p.fullTemp)) · \(p.source.label)").font(.system(size: 10)).foregroundStyle(Theme.faint)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(get: { p.active }, set: { v in var q = p; q.active = v; state.update(q) }))
                                .toggleStyle(BreezeSwitch(small: true)).labelsHidden()
                        }
                        .opacity(state.mode == .presets ? 1 : 0.45)
                    }
                }
                .padding(12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if state.service != .running && !state.noFan {
                Text(state.service == .notInstalled ? "Fan control is not enabled yet. Open Breeze to enable it." : state.controlSummary)
                    .font(.system(size: 11)).foregroundStyle(Color(hex: 0xFF8A4C))
            }

            HStack {
                Button("Open Breeze") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                Spacer()
                SupportMenu(label: Image(systemName: "heart").foregroundStyle(Color(hex: 0xFF6B81)))
                MenuBarOptions(label: Image(systemName: "gearshape"))
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .frame(width: 330)
        .background(Theme.bg)
    }

    private func mini(_ name: String, _ symbol: String, _ v: Double?, symbolColor: Color? = nil) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(symbolColor ?? v.map(Theme.temp) ?? Theme.faint)
            Text(formatTemp(v)).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Theme.text)
            Text(name).font(.system(size: 10)).foregroundStyle(Theme.faint)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

@MainActor
enum Snapshot {
    static func render(to path: String, menu: String?) {
        _ = NSApplication.shared
        let state = AppState(startTimer: false)
        save(DashboardView(animated: false, scrollable: false).environment(state).frame(width: 1120).preferredColorScheme(.dark), path)
        if let menu { save(MenuPanel(animated: false).environment(state).preferredColorScheme(.dark), menu) }
    }

    private static func save(_ view: some View, _ path: String) {
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let img = r.cgImage else { print("render failed"); return }
        let rep = NSBitmapImageRep(cgImage: img)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        print("saved: \(path)")
    }
}

/// Show or hide the hottest temperature and the fan speed next to the menu bar icon.
struct MenuBarOptions<Label: View>: View {
    @Environment(AppState.self) private var state
    var label: Label

    var body: some View {
        Menu {
            MenuBarToggles()
        } label: { label }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Menu bar")
    }
}

struct MenuBarToggles: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var s = state
        Section("Menu bar shows") {
            Toggle("Hottest temperature", isOn: $s.menuShowTemp)
            Toggle("Fan speed (while spinning)", isOn: $s.menuShowRPM)
        }
    }
}
