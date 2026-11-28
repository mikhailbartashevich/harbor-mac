import SwiftUI
import AppKit
import DroidKit

/// Full-area highlight while files are dragged over a drop target.
struct DropOverlay: View {
    var title: String
    var subtitle: String
    var symbol: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.accentColor.opacity(0.10))
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [10, 7]))
            VStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.bounce, value: title)
                Text(title).font(.title2.bold())
                Text(subtitle).foregroundStyle(.secondary)
            }
            .padding(34)
            .glassEffect(.regular, in: .rect(cornerRadius: 26))
        }
        .padding(10)
        .allowsHitTesting(false)
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }
}

/// Centered illustration + text for empty and error states.
struct EmptyState<Actions: View>: View {
    var symbol: String
    var title: String
    var message: String
    var tint: Color = .mint
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 38, weight: .medium))
                .foregroundStyle(tint.gradient)
                .frame(width: 84, height: 84)
                .glassEffect(.regular.tint(tint.opacity(0.12)), in: .circle)
            Text(title).font(.title3.bold())
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            actions
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(symbol: String, title: String, message: String, tint: Color = .mint) {
        self.init(symbol: symbol, title: title, message: message, tint: tint, actions: { EmptyView() })
    }
}

/// The floating notification pills at the bottom of the window.
struct ToastStack: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 8) {
            ForEach(model.toasts) { toast in
                HStack(spacing: 10) {
                    Image(systemName: toast.symbol)
                        .foregroundStyle(toast.tint)
                        .font(.system(size: 15, weight: .semibold))
                    Text(toast.text)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(maxWidth: 520)
                .glassEffect(.regular, in: .capsule)
                .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
                .onTapGesture { withAnimation(.smooth) { model.toasts.removeAll { $0.id == toast.id } } }
            }
        }
    }
}
