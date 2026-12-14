import SwiftUI

enum ControlMode: String, CaseIterable, Identifiable {
    case auto = "Auto"
    case presets = "Presets"
    case manual = "Manual"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .auto: return "apple.logo"
        case .presets: return "slider.horizontal.3"
        case .manual: return "hand.point.up.left.fill"
        }
    }
}

extension AppState {
    var mode: ControlMode {
        get {
            if !config.enabled { return .auto }
            return config.manualRPM == nil ? .presets : .manual
        }
        set {
            var c = config
            switch newValue {
            case .auto: c.enabled = false
            case .presets: c.enabled = true; c.manualRPM = nil
            case .manual: c.enabled = true; c.manualRPM = c.manualRPM ?? lastManualRPM
            }
            config = c
        }
    }
}

/// Who runs the fan: macOS, your presets, or you.
struct ModeControl: View {
    @Environment(AppState.self) private var state
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ControlMode.allCases) { m in
                let on = state.mode == m
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { state.mode = m }
                } label: {
                    HStack(spacing: 5) {
                        if !compact { Image(systemName: m.symbol).font(.system(size: 10, weight: .semibold)) }
                        Text(m.rawValue).font(.system(size: compact ? 11 : 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, compact ? 6 : 8)
                    .foregroundStyle(on ? Theme.bg : Theme.muted)
                    .background(on ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.cardHi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// RPM slider for manual mode, with quick buttons.
struct ManualRPMControl: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let fan = state.fan
        let lo = fan?.minRPM ?? 2000, hi = fan?.maxRPM ?? 6500
        let value = Binding<Double>(
            get: { state.config.manualRPM ?? state.lastManualRPM },
            set: { v in
                let r = (v / 50).rounded() * 50
                state.config.manualRPM = r
                state.lastManualRPM = r
            })
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("SET RPM").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(Theme.faint)
                Spacer()
                Text(formatRPM(value.wrappedValue)).font(.system(size: 16, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Theme.text)
                Text("RPM").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.faint)
            }
            Slider(value: value, in: lo...hi).tint(Theme.accent)
            HStack(spacing: 6) {
                ForEach([("Min", 0.0), ("50%", 0.5), ("75%", 0.75), ("Max", 1.0)], id: \.0) { label, f in
                    let target = lo + (hi - lo) * f
                    let on = abs(value.wrappedValue - (target / 50).rounded() * 50) < 1
                    Button { value.wrappedValue = target } label: {
                        Text(label).font(.system(size: 11, weight: .semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 5)
                            .foregroundStyle(on ? Theme.accent : Theme.muted)
                            .background(on ? Theme.accent.opacity(0.15) : Theme.cardHi, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
