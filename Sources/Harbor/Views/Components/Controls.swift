import SwiftUI
import AppKit
import DroidKit

/// Circular glass icon button with a tooltip.
struct GlassIconButton: View {
    var symbol: String
    var help: String
    var disabled = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 18, height: 18)
        }
        .glassButton()
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .disabled(disabled)
        .help(help)
    }
}

struct SearchField: View {
    @Binding var text: String
    var prompt: String
    var width: CGFloat = 220

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Clear search")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: width)
        .glassEffect(.regular, in: .capsule)
    }
}

extension View {
    /// A neutral Liquid Glass button. Without `.tint(nil)` the app-wide mint tint would colour every glass button.
    func glassButton() -> some View { buttonStyle(.glass).tint(nil) }
}
