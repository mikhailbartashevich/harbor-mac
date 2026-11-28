import SwiftUI
import AppKit
import DroidKit

/// Shown when no device is plugged in or paired yet.
struct NoDeviceView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 26) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [.mint.opacity(0.35), .clear], center: .center, startRadius: 10, endRadius: 120))
                    .frame(width: 240, height: 240)
                Image(systemName: "smartphone")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(LinearGradient(colors: [.mint, .teal], startPoint: .top, endPoint: .bottom))
                    .frame(width: 130, height: 130)
                    .glassEffect(.regular, in: .circle)
                    .symbolEffect(.pulse, options: .nonRepeating)
            }
            .frame(height: 170)

            VStack(spacing: 8) {
                Text("Connect your Android device")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Plug it in with a USB cable, or pair it over Wi-Fi. Harbor picks it up automatically.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 14) {
                Step(number: 1, title: "Turn on Developer options",
                     detail: "Settings → About phone → tap Build number seven times.")
                Step(number: 2, title: "Enable USB debugging",
                     detail: "Settings → System → Developer options → USB debugging.")
                Step(number: 3, title: "Plug in and tap Allow",
                     detail: "Tick “Always allow from this computer” in the prompt on the phone.")
            }
            .padding(22)
            .frame(width: 460, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))

            HStack(spacing: 12) {
                Button {
                    model.showPairing = true
                } label: {
                    Label("Pair over Wi-Fi", systemImage: "qrcode")
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
                Button {
                    model.restartADB()
                } label: {
                    Label("Restart adb", systemImage: "arrow.clockwise")
                }
                .glassButton()
                .controlSize(.extraLarge)
                .help("Kill and restart the adb server — helps when a plugged-in phone doesn't show up")
            }
        }
        .padding(40)
        .entrance(0)
    }
}

private struct Step: View {
    var number: Int
    var title: String
    var detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(LinearGradient(colors: [.mint, .teal], startPoint: .top, endPoint: .bottom), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

/// A device that's visible to adb but not usable yet (unauthorized, offline, recovery…).
struct DeviceStateView: View {
    @ObservedObject var model: AppModel
    var device: Device

    var body: some View {
        switch device.state {
        case .unauthorized:
            EmptyState(symbol: "lock.shield", title: "Allow USB debugging on your phone",
                       message: "A prompt is waiting on \(model.name(for: device)). Tick “Always allow from this computer” and tap Allow. No prompt? Unplug the cable and plug it back in.",
                       tint: .orange) {
                ProgressView().controlSize(.small).padding(.top, 4)
            }
        case .offline:
            EmptyState(symbol: "bolt.horizontal.circle", title: "The device is offline",
                       message: "Reconnect the cable or unlock the phone. If it stays offline, restart the adb server.",
                       tint: .gray) {
                Button("Restart adb", systemImage: "arrow.clockwise") { model.restartADB() }
                    .glassButton().controlSize(.large)
            }
        case .noPermissions:
            EmptyState(symbol: "exclamationmark.lock", title: "No permission to talk to this device",
                       message: "Try another cable or USB port, then restart the adb server.", tint: .red) {
                Button("Restart adb", systemImage: "arrow.clockwise") { model.restartADB() }
                    .glassButton().controlSize(.large)
            }
        default:
            EmptyState(symbol: "wrench.and.screwdriver", title: "\(model.name(for: device)) is in \(device.state.rawValue) mode",
                       message: "Files and apps are available once the device boots into Android.", tint: .yellow) {
                if let adb = model.adb {
                    Button("Reboot to Android", systemImage: "restart") {
                        Task { _ = try? await adb.run(["reboot"], serial: device.serial) }
                    }
                    .glassButton().controlSize(.large)
                }
            }
        }
    }
}

/// adb can't be found anywhere on this Mac.
struct ADBMissingView: View {
    @ObservedObject var model: AppModel
    private let command = "brew install --cask android-platform-tools"

    var body: some View {
        EmptyState(symbol: "wrench.adjustable", title: "Android platform tools aren't installed",
                   message: "Harbor drives your phone through adb. Install it with Homebrew, or point Harbor at an existing copy (Android Studio keeps one in ~/Library/Android/sdk/platform-tools).",
                   tint: .orange) {
            VStack(spacing: 14) {
                HStack {
                    Text(command)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                        model.toast("Copied — paste it into Terminal", .info)
                    } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.plain)
                        .help("Copy the command")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
                HStack(spacing: 10) {
                    Button("Check Again", systemImage: "arrow.clockwise") { model.retryADB() }
                        .buttonStyle(.glassProminent)
                    Button("Choose adb…", systemImage: "folder") { model.chooseADB() }
                        .glassButton()
                }
                .controlSize(.large)
            }
            .padding(.top, 6)
        }
    }
}
