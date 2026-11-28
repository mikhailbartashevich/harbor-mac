import SwiftUI
import AppKit
import DroidKit

/// A Liquid Glass panel with a small titled header.
struct GlassCard<Content: View, Accessory: View>: View {
    var title: String
    var symbol: String
    var tint: Color = .mint
    var padding: CGFloat = 18
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                IconBadge(symbol: symbol, tint: tint, size: 24)
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                accessory
            }
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }
}

extension GlassCard where Accessory == EmptyView {
    init(title: String, symbol: String, tint: Color = .mint, padding: CGFloat = 18, @ViewBuilder content: () -> Content) {
        self.init(title: title, symbol: symbol, tint: tint, padding: padding, accessory: { EmptyView() }, content: content)
    }
}

struct IconBadge: View {
    var symbol: String
    var tint: Color
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.18), in: .circle)
    }
}

/// Big rounded page title with a subtitle and trailing controls.
struct PageHeader<Trailing: View>: View {
    var title: String
    var subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

/// Small capsule with an icon, used for facts like “Android 15”.
struct Chip: View {
    var text: String
    var symbol: String?
    var tint: Color = .secondary

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).foregroundStyle(tint) }
            Text(text)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: .capsule)
    }
}

/// Rounded-square avatar with a stable colour derived from the text (apps have no icons over adb).
struct Monogram: View {
    var text: String
    var seed: String
    var size: CGFloat = 40

    var body: some View {
        let hue = Self.hue(seed)
        let initials = text.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(LinearGradient(
                colors: [Color(hue: hue, saturation: 0.55, brightness: 0.98), Color(hue: (hue + 0.07).truncatingRemainder(dividingBy: 1), saturation: 0.78, brightness: 0.72)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 1)
            }
            .overlay {
                Text(initials.isEmpty ? "?" : initials)
                    .font(.system(size: size * (initials.count > 1 ? 0.36 : 0.44), weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
            }
            .frame(width: size, height: size)
    }

    static func hue(_ s: String) -> Double {
        var h: UInt32 = 5381
        for b in s.utf8 { h = (h &* 33) &+ UInt32(b) }
        return Double(h % 360) / 360
    }
}

/// Progress ring that sweeps in once when it appears or its value changes.
struct RingGauge<Label: View>: View {
    var value: Double
    var tint: Color
    var lineWidth: CGFloat = 10
    @ViewBuilder var label: Label
    @StateObject private var shown = Flag()

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.16), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: shown.on ? max(0.001, min(1, value)) : 0.001)
                .stroke(
                    AngularGradient(colors: [tint.opacity(0.65), tint], center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * max(0.01, value))),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            label
        }
        .onAppear { DispatchQueue.main.async { withAnimation(.spring(duration: 1.1, bounce: 0.2)) { shown.on = true } } }
    }
}
