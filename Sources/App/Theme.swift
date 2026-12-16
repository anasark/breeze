import SwiftUI

enum Theme {
    static let bg = Color(hex: 0x0D1015)
    static let card = Color(hex: 0x151A21)
    static let cardHi = Color(hex: 0x1B212A)
    static let stroke = Color.white.opacity(0.06)
    static let text = Color(hex: 0xE9EDF3)
    static let muted = Color(hex: 0x8B94A4)
    static let faint = Color(hex: 0x5A6372)
    static let accent = Color(hex: 0x3DD6C6)
    /// Battery charging.
    static let charge = Color(hex: 0x3DD6A0)

    /// Temperature colors: cool blue → green → yellow → orange → red.
    static func temp(_ t: Double) -> Color {
        switch t {
        case ..<35: return Color(hex: 0x4FB3FF)
        case ..<50: return Color(hex: 0x3DD6A0)
        case ..<70: return Color(hex: 0xF2C94C)
        case ..<85: return Color(hex: 0xFF8A4C)
        default: return Color(hex: 0xFF4D5E)
        }
    }

    static let heatGradient = Gradient(colors: [Color(hex: 0x4FB3FF), Color(hex: 0x3DD6A0), Color(hex: 0xF2C94C), Color(hex: 0xFF8A4C), Color(hex: 0xFF4D5E)])
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke))
    }
}

struct SectionTitle: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
            if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(Theme.faint) }
            Spacer()
        }
    }
}

func formatTemp(_ t: Double?) -> String {
    guard let t else { return "–" }
    return String(format: "%.0f°", t)
}

func formatRPM(_ r: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.groupingSeparator = "."
    return f.string(from: NSNumber(value: Int(r.rounded()))) ?? "\(Int(r))"
}
