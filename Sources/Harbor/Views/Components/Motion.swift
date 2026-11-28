import SwiftUI
import AppKit
import DroidKit

final class Flag: ObservableObject { @Published var on = false }

/// Lift and glow on hover.
struct HoverLift: ViewModifier {
    @StateObject private var hover = Flag()
    var scale: CGFloat = 1.02

    func body(content: Content) -> some View {
        content
            .scaleEffect(hover.on ? scale : 1)
            .animation(.spring(duration: 0.3, bounce: 0.35), value: hover.on)
            .onHover { hover.on = $0 }
    }
}

/// Cards rise and fade in once, staggered.
struct Entrance: ViewModifier {
    var index: Int
    @StateObject private var shown = Flag()

    func body(content: Content) -> some View {
        content
            .opacity(shown.on ? 1 : 0)
            .offset(y: shown.on ? 0 : 22)
            .blur(radius: shown.on ? 0 : 6)
            .onAppear {
                withAnimation(.spring(duration: 0.7, bounce: 0.25).delay(Double(index) * 0.05)) { shown.on = true }
            }
    }
}

extension View {
    func hoverLift(_ scale: CGFloat = 1.02) -> some View { modifier(HoverLift(scale: scale)) }
    func entrance(_ index: Int) -> some View { modifier(Entrance(index: index)) }
}
