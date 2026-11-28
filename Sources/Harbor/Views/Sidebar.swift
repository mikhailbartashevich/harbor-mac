import SwiftUI
import AppKit
import DroidKit

struct Sidebar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AppGlyph(size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Harbor").font(.system(size: 17, weight: .bold, design: .rounded))
                    Text("Your Android, docked").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    SidebarHeading(text: "Devices")
                    if model.devices.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Looking for devices…")
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                    }
                    ForEach(model.devices) { device in
                        DeviceRow(device: device, name: model.name(for: device), selected: device.serial == model.selectedSerial) {
                            model.select(device)
                        }
                        .contextMenu {
                            Button("Copy Serial") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(device.serial, forType: .string)
                            }
                            if device.isWireless {
                                Button("Disconnect", role: .destructive) { model.disconnect(device) }
                            }
                        }
                    }

                    if model.selectedDevice?.isReady == true {
                        SidebarHeading(text: "Browse").padding(.top, 14)
                        ForEach(Section.allCases) { section in
                            SectionRow(section: section, selected: model.section == section) {
                                model.section = section
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.never)

            VStack(spacing: 8) {
                Button {
                    model.showPairing = true
                } label: {
                    Label("Connect over Wi-Fi", systemImage: "wifi")
                        .frame(maxWidth: .infinity)
                }
                .glassButton()
                .controlSize(.large)
                .help("Pair a phone with a QR code or a pairing code, or connect to an IP address")

                Picker("Appearance", selection: $model.appearance) {
                    ForEach(Appearance.allCases) { mode in
                        Image(systemName: mode.symbol).tag(mode).help(mode.title)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Appearance: follow the system, or always light or dark")

                if let version = model.adbVersion {
                    Text("adb \(version)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .help(model.adb?.executable.path ?? "")
                }
            }
            .padding(14)
        }
    }
}

struct SidebarHeading: View {
    var text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .tracking(1)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
    }
}

struct DeviceRow: View {
    var device: Device
    var name: String
    var selected: Bool
    var action: () -> Void

    private var status: (String, Color) {
        switch device.state {
        case .device: (device.isWireless ? "Wi-Fi" : "USB", .green)
        case .unauthorized: ("Waiting for approval", .orange)
        case .offline: ("Offline", .gray)
        case .recovery: ("Recovery", .yellow)
        case .sideload: ("Sideload", .yellow)
        case .bootloader: ("Bootloader", .yellow)
        case .authorizing, .connecting: ("Connecting…", .yellow)
        case .noPermissions: ("No permission", .red)
        default: (device.state.rawValue.capitalized, .gray)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: device.isReady ? [.mint, .teal] : [.gray.opacity(0.7), .gray.opacity(0.45)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: device.isWireless ? "wifi" : "smartphone")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle().fill(status.1).frame(width: 6, height: 6)
                        Text(status.0)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.accentColor.opacity(0.18))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(device.serial)
    }
}

struct SectionRow: View {
    var section: Section
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: section.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? .white : section.tint)
                    .frame(width: 26, height: 26)
                    .background(selected ? AnyShapeStyle(section.tint.gradient) : AnyShapeStyle(section.tint.opacity(0.15)),
                                in: .rect(cornerRadius: 7, style: .continuous))
                Text(section.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer()
                Text("⌘\(String(section.shortcut.character))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.primary.opacity(0.07))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The app's mark: a phone with a two-way arrow, in the accent gradient.
struct AppGlyph: View {
    var size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.3, green: 0.92, blue: 0.72), Color(red: 0.12, green: 0.55, blue: 0.78), Color(red: 0.38, green: 0.32, blue: 0.86)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            .shadow(color: .teal.opacity(0.35), radius: 6, y: 3)
    }
}
