import SwiftUI
import AppKit
import DroidKit

enum Section: String, CaseIterable, Identifiable {
    case overview, files, apps, shell
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: "Overview"
        case .files: "Files"
        case .apps: "Apps"
        case .shell: "Shell"
        }
    }
    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.67percent"
        case .files: "folder.fill"
        case .apps: "square.grid.2x2.fill"
        case .shell: "terminal.fill"
        }
    }
    var tint: Color {
        switch self {
        case .overview: .mint
        case .files: .blue
        case .apps: .orange
        case .shell: .purple
        }
    }
    var shortcut: KeyEquivalent {
        switch self {
        case .overview: "1"
        case .files: "2"
        case .apps: "3"
        case .shell: "4"
        }
    }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }
}

struct Toast: Identifiable, Equatable {
    enum Style { case success, error, info }
    let id = UUID()
    var text: String
    var style: Style

    var symbol: String {
        switch style {
        case .success: "checkmark.circle.fill"
        case .error: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }
    var tint: Color {
        switch style {
        case .success: .green
        case .error: .orange
        case .info: .blue
        }
    }
}
