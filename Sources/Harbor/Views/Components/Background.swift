import SwiftUI
import AppKit
import DroidKit

struct AuroraBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        MeshGradient(
            width: 3, height: 3,
            points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.6, 0.42], [1, 0.5], [0, 1], [0.45, 1], [1, 1]],
            colors: dark ? [
                Color(red: 0.03, green: 0.06, blue: 0.10), Color(red: 0.02, green: 0.17, blue: 0.19), Color(red: 0.07, green: 0.06, blue: 0.17),
                Color(red: 0.03, green: 0.13, blue: 0.13), Color(red: 0.05, green: 0.08, blue: 0.15), Color(red: 0.12, green: 0.07, blue: 0.24),
                Color(red: 0.02, green: 0.04, blue: 0.08), Color(red: 0.03, green: 0.12, blue: 0.15), Color(red: 0.08, green: 0.05, blue: 0.14),
            ] : [
                Color(red: 0.90, green: 0.97, blue: 0.96), Color(red: 0.80, green: 0.95, blue: 0.92), Color(red: 0.90, green: 0.90, blue: 0.99),
                Color(red: 0.86, green: 0.96, blue: 0.93), Color(red: 0.95, green: 0.96, blue: 0.99), Color(red: 0.88, green: 0.86, blue: 0.99),
                Color(red: 0.94, green: 0.97, blue: 0.99), Color(red: 0.84, green: 0.94, blue: 0.96), Color(red: 0.93, green: 0.90, blue: 0.98),
            ]
        )
        .ignoresSafeArea()
    }
}
