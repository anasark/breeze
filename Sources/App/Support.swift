import AppKit
import SwiftUI

/// Where people can support Breeze. Ko-fi takes cards and PayPal worldwide; Trakteer takes QRIS and e-wallets in Indonesia.
enum SupportLinks {
    static let koFi = URL(string: "https://ko-fi.com/anasark")!
    static let trakteer = URL(string: "https://trakteer.id/anasark")!
}

/// "♥ Support" menu: pick Ko-fi or Trakteer, opened in the browser.
struct SupportMenu<Label: View>: View {
    var label: Label

    var body: some View {
        Menu {
            Section("Breeze is free. If it helps you, a tip keeps it going.") {
                Button("Ko-fi · card or PayPal") { NSWorkspace.shared.open(SupportLinks.koFi) }
                Button("Trakteer · QRIS, GoPay, OVO, DANA (Indonesia)") { NSWorkspace.shared.open(SupportLinks.trakteer) }
            }
        } label: { label }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Support Breeze")
    }
}

/// Pill-shaped label for the main window header.
struct SupportPill: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "heart.fill").font(.system(size: 10, weight: .bold))
            Text("Support").font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(Color(hex: 0xFF6B81))
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Color(hex: 0xFF6B81).opacity(0.13), in: Capsule())
    }
}
