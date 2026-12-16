import AppKit
import SwiftUI

/// Hand-drawn fan blades that spin with the RPM.
/// The spin runs in Core Animation, so the app does no work per frame.
struct FanBlades: View {
    var rpm: Double
    var color: Color
    var animated = true

    var body: some View {
        if animated {
            // Slowed down so it stays easy on the eyes: 6000 RPM ≈ 1.5 turns a second.
            Spinner(turnsPerSecond: rpm / 4000, color: color)
        } else {
            BladeArt(color: color).rotationEffect(.degrees(18))
        }
    }
}

struct BladeArt: View {
    var color: Color

    var body: some View {
        BladeShape()
            .fill(color.gradient)
            .overlay(Circle().fill(Theme.card).frame(width: 14, height: 14).overlay(Circle().fill(color).frame(width: 6, height: 6)))
    }
}

/// Draws the blades once into a layer and lets Core Animation turn it.
struct Spinner: NSViewRepresentable {
    var turnsPerSecond: Double
    var color: Color

    func makeNSView(context: Context) -> SpinnerView { SpinnerView() }

    func updateNSView(_ view: SpinnerView, context: Context) {
        view.color = color
        view.turnsPerSecond = turnsPerSecond
    }
}

final class SpinnerView: NSView {
    private let blades = CALayer()
    private var drawn: (Color, CGSize, CGFloat)?

    var color: Color = .clear { didSet { if color != oldValue { redraw() } } }
    var turnsPerSecond: Double = 0 { didSet { if turnsPerSecond != oldValue { applySpeed() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(blades)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        blades.bounds = CGRect(origin: .zero, size: bounds.size)
        blades.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
        redraw()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        redraw()
        applySpeed()
    }

    private func redraw() {
        let size = bounds.size, scale = window?.backingScaleFactor ?? 2
        guard size.width > 0, size.height > 0 else { return }
        if let d = drawn, d.0 == color, d.1 == size, d.2 == scale { return }
        let renderer = ImageRenderer(content: BladeArt(color: color).frame(width: size.width, height: size.height))
        renderer.scale = scale
        blades.contents = renderer.cgImage
        blades.contentsScale = scale
        drawn = (color, size, scale)
    }

    private func applySpeed() {
        if blades.animation(forKey: "spin") == nil {
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = -2 * Double.pi // clockwise
            spin.duration = 1
            spin.repeatCount = .infinity
            spin.isRemovedOnCompletion = false
            blades.add(spin, forKey: "spin")
        }
        // Change speed without a jump: carry the current angle over.
        let now = CACurrentMediaTime()
        let local = blades.convertTime(now, from: nil)
        blades.beginTime = now
        blades.timeOffset = local
        blades.speed = Float(max(0, turnsPerSecond))
    }
}

struct BladeShape: Shape {
    var blades = 5

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        for i in 0..<blades {
            let a = Double(i) / Double(blades) * 2 * .pi
            func pt(_ angle: Double, _ radius: Double) -> CGPoint {
                CGPoint(x: c.x + cos(angle) * radius, y: c.y + sin(angle) * radius)
            }
            p.move(to: pt(a - 0.15, r * 0.18))
            p.addQuadCurve(to: pt(a + 0.55, r * 0.98), control: pt(a - 0.35, r * 0.75))
            p.addQuadCurve(to: pt(a + 0.45, r * 0.18), control: pt(a + 0.75, r * 0.45))
            p.closeSubpath()
        }
        return p
    }
}

/// RPM ring with a heat gradient.
struct FanRing: View {
    var rpm: Double
    var maxRPM: Double
    var lineWidth: CGFloat = 14
    var animated = true

    private var fraction: Double { maxRPM > 0 ? min(max(rpm / maxRPM, 0), 1) : 0 }

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(Theme.cardHi, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle()
                .trim(from: 0, to: 0.75 * fraction)
                .stroke(AngularGradient(gradient: Theme.heatGradient, center: .center, startAngle: .degrees(0), endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
                .animation(.easeInOut(duration: 0.8), value: fraction)
        }
    }
}

/// Small chart of a preset curve: temperature across, RPM up.
struct CurveView: View {
    var preset: Preset
    var minRPM: Double
    var maxRPM: Double
    var current: Double?
    var showAxes = false

    var range: ClosedRange<Double> {
        let lo = floor(preset.startTemp - 6), hi = ceil(max(preset.fullTemp + 6, preset.startTemp + 10))
        return lo...hi
    }

    func rpm(at t: Double) -> Double { curveRPM(preset, temp: t, minRPM: minRPM, maxRPM: maxRPM) ?? minRPM }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let x = { (t: Double) in (t - range.lowerBound) / (range.upperBound - range.lowerBound) * w }
            let y = { (r: Double) in h - (r - minRPM * 0.8) / (maxRPM - minRPM * 0.8) * h }
            let steps = 80
            let points = (0...steps).map { i -> CGPoint in
                let t = range.lowerBound + (range.upperBound - range.lowerBound) * Double(i) / Double(steps)
                return CGPoint(x: x(t), y: y(rpm(at: t)))
            }
            ZStack(alignment: .topLeading) {
                if showAxes {
                    ForEach([0.25, 0.5, 0.75], id: \.self) { f in
                        Path { p in p.move(to: CGPoint(x: 0, y: h * f)); p.addLine(to: CGPoint(x: w, y: h * f)) }
                            .stroke(Theme.stroke, lineWidth: 1)
                    }
                }
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h))
                    points.forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Theme.temp(preset.fullTemp).opacity(0.28), .clear], startPoint: .top, endPoint: .bottom))
                Path { p in p.addLines(points) }
                    .stroke(LinearGradient(gradient: Theme.heatGradient, startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                // Dashed line: below it, macOS runs the fan.
                Path { p in p.move(to: CGPoint(x: x(preset.startTemp), y: 0)); p.addLine(to: CGPoint(x: x(preset.startTemp), y: h)) }
                    .stroke(Theme.faint, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                if let c = current, range.contains(c) {
                    Circle().fill(Theme.temp(c)).frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Theme.card, lineWidth: 2))
                        .position(x: x(c), y: y(rpm(at: c)))
                }
                if showAxes {
                    Text("\(Int(range.lowerBound))°").font(.system(size: 10)).foregroundStyle(Theme.faint).position(x: 12, y: h + 10)
                    Text("\(Int(range.upperBound))°").font(.system(size: 10)).foregroundStyle(Theme.faint).position(x: w - 12, y: h + 10)
                    Text("macOS").font(.system(size: 10)).foregroundStyle(Theme.faint)
                        .position(x: max(28, x(preset.startTemp) / 2), y: h - 10)
                }
            }
        }
    }
}

struct Pill: View {
    var text: String
    var color: Color
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .bold)) }
            else { Circle().fill(color).frame(width: 7, height: 7) }
            Text(text).font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(color.opacity(0.13), in: Capsule())
    }
}

/// Thin temperature bar, 20–100°C.
struct TempBar: View {
    var value: Double
    /// While the battery charges: position (0...1) of a light that runs along the bar.
    var sweep: Double? = nil

    var body: some View {
        GeometryReader { geo in
            let f = min(max((value - 20) / 80, 0.03), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.cardHi)
                Capsule().fill(Theme.temp(value)).frame(width: geo.size.width * f)
                if let sweep {
                    let w = geo.size.width * 0.35
                    LinearGradient(colors: [Theme.charge.opacity(0), Theme.charge.opacity(0.9), Theme.charge.opacity(0)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: w)
                        .offset(x: (geo.size.width + w) * sweep - w)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 4)
    }
}

/// Drives the charging look: hands its content a phase that loops 0...1 every two seconds.
/// Holds still (for snapshots) when not active.
struct ChargingPulse<Content: View>: View {
    var active: Bool
    var period: Double = 2
    @ViewBuilder var content: (Double) -> Content

    var body: some View {
        if active {
            TimelineView(.animation(minimumInterval: 1.0 / 20)) { ctx in
                content(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period)
            }
        } else {
            content(0.55)
        }
    }
}

/// Breeze's own switch: same look everywhere, and it renders in snapshots (the system switch does not).
struct BreezeSwitch: ToggleStyle {
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        let w: CGFloat = small ? 30 : 38, h: CGFloat = small ? 18 : 22
        HStack(spacing: 8) {
            configuration.label
            Capsule()
                .fill(configuration.isOn ? Theme.accent : Theme.cardHi)
                .overlay(Capsule().strokeBorder(Theme.stroke))
                .frame(width: w, height: h)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                        .frame(width: h - 4, height: h - 4).padding(2)
                }
                .animation(.easeInOut(duration: 0.15), value: configuration.isOn)
                .onTapGesture { configuration.isOn.toggle() }
        }
    }
}
