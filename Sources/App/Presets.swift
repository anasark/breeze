import SwiftUI

struct PresetsSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Presets", detail: state.mode == .presets ? "Several can be on at once; the one asking for the fastest fan wins" : "Not used in \(state.mode.rawValue) mode. Switch to Presets to use them.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                ForEach(state.config.presets) { p in
                    PresetCard(preset: p) { state.editing = PresetDraft(p) }
                }
                Button { state.editing = PresetDraft(state.addPreset()) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "plus").font(.system(size: 18, weight: .semibold))
                        Text("New preset").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 168)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Theme.faint.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct PresetCard: View {
    @Environment(AppState.self) private var state
    var preset: Preset
    var onEdit: () -> Void

    var body: some View {
        let fan = state.fan
        let current = state.sources[preset.source]
        let winning = state.status?.manual == true && state.status?.winner == preset.name
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(preset.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        HStack(spacing: 4) {
                            Image(systemName: preset.source.symbol).font(.system(size: 10))
                            Text(preset.source.label).font(.system(size: 11))
                            if let current { Text("· \(formatTemp(current))").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.temp(current)) }
                        }
                        .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { preset.active },
                        set: { v in var p = preset; p.active = v; state.update(p) }))
                        .toggleStyle(BreezeSwitch(small: true)).labelsHidden()
                }
                CurveView(preset: preset, minRPM: fan?.minRPM ?? 2000, maxRPM: fan?.maxRPM ?? 6500, current: current)
                    .frame(height: 64)
                    .opacity(preset.active ? 1 : 0.4)
                HStack {
                    Text("\(formatTemp(preset.startTemp)) → \(formatRPM(preset.startRPM))  ·  \(formatTemp(preset.fullTemp)) → max")
                        .font(.system(size: 11, design: .rounded)).foregroundStyle(Theme.muted)
                    Spacer()
                    if winning { Pill(text: "in control", color: Theme.accent) }
                    Button(action: onEdit) { Image(systemName: "slider.horizontal.3") }
                        .buttonStyle(.plain).foregroundStyle(Theme.muted).help("Edit preset")
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(winning ? Theme.accent.opacity(0.6) : .clear, lineWidth: 1.5))
        .opacity(state.mode == .presets ? 1 : 0.5)
    }
}

struct PresetEditor: View {
    @Environment(AppState.self) private var state
    @Bindable var draft: PresetDraft
    var onClose: () -> Void

    var body: some View {
        let fan = state.fan
        let minRPM = fan?.minRPM ?? 2000, maxRPM = fan?.maxRPM ?? 6500
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                TextField("Preset name", text: $draft.preset.name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text)
                Toggle("On", isOn: $draft.preset.active).toggleStyle(BreezeSwitch()).foregroundStyle(Theme.text)
            }

            VStack(alignment: .leading, spacing: 8) {
                label("Watch the temperature of")
                HStack(spacing: 8) {
                    ForEach(SensorSource.allCases) { s in
                        let on = draft.preset.source == s
                        Button { draft.preset.source = s } label: {
                            VStack(spacing: 5) {
                                Image(systemName: s.symbol).font(.system(size: 14))
                                Text(s.label).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                                Text(formatTemp(state.sources[s])).font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(state.sources[s].map(Theme.temp) ?? Theme.faint)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .foregroundStyle(on ? Theme.text : Theme.muted)
                            .background(on ? Theme.accent.opacity(0.16) : Theme.cardHi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Theme.accent : .clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Card(padding: 16) {
                CurveView(preset: draft.preset, minRPM: minRPM, maxRPM: maxRPM, current: state.sources[draft.preset.source], showAxes: true)
                    .frame(height: 150).padding(.bottom, 14)
            }

            slider("Take over the fan at", value: $draft.preset.startTemp, range: 25...100, step: 0.5,
                   text: String(format: "%.1f°C", draft.preset.startTemp))
                .onChange(of: draft.preset.startTemp) { _, v in if draft.preset.fullTemp < v + 0.5 { draft.preset.fullTemp = v + 0.5 } }
            slider("Starting speed", value: $draft.preset.startRPM, range: minRPM...maxRPM, step: 50,
                   text: "\(formatRPM(draft.preset.startRPM)) RPM")
            slider("Full speed at", value: $draft.preset.fullTemp, range: 25.5...105, step: 0.5,
                   text: String(format: "%.1f°C", draft.preset.fullTemp))
                .onChange(of: draft.preset.fullTemp) { _, v in if draft.preset.startTemp > v - 0.5 { draft.preset.startTemp = v - 0.5 } }

            Text("Below \(formatTemp(draft.preset.startTemp)) macOS runs the fan. From \(formatTemp(draft.preset.startTemp)) the fan spins at \(formatRPM(draft.preset.startRPM)) RPM and rises steadily to full speed at \(formatTemp(draft.preset.fullTemp)).")
                .font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Delete preset", role: .destructive) { state.delete(draft.preset.id); onClose() }
                Spacer()
                Button("Cancel", action: onClose).keyboardShortcut(.cancelAction)
                Button("Save") { state.update(draft.preset); onClose() }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Theme.accent)
            }
        }
        .padding(24)
        .frame(width: 620)
        .background(Theme.bg)
        .preferredColorScheme(.dark)
    }

    private func label(_ s: String) -> some View {
        Text(s.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(Theme.faint)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                label(title)
                Spacer()
                Text(text).font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.text)
            }
            // Rounded by hand: a `step` on a macOS Slider draws a row of tick dots under it.
            Slider(value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = ($0 / step).rounded() * step }), in: range)
                .tint(Theme.accent)
        }
    }
}

/// Copy of the preset being edited; saved only on Save.
@Observable
final class PresetDraft: Identifiable {
    var preset: Preset
    var id: UUID { preset.id }
    init(_ p: Preset) { preset = p }
}
