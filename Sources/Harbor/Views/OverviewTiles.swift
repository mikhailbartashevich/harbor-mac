import SwiftUI
import AppKit
import DroidKit

struct HeroCard: View {
    @ObservedObject var model: OverviewModel
    @ObservedObject var app: AppModel

    var body: some View {
        let info = model.info
        HStack(spacing: 24) {
            PhoneGlyph()
            VStack(alignment: .leading, spacing: 8) {
                Text(info?.title ?? model.device.displayName)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(info.map { "\($0.manufacturer) \($0.model)" } ?? model.device.serial)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    if let info {
                        Chip(text: "Android \(info.androidVersion)", symbol: "sparkles", tint: .mint)
                        Chip(text: "API \(info.sdk)", symbol: "number", tint: .blue)
                        Chip(text: info.abi, symbol: "cpu", tint: .purple)
                    }
                    Chip(text: model.device.isWireless ? "Wi-Fi" : "USB",
                         symbol: model.device.isWireless ? "wifi" : "cable.connector", tint: .green)
                }
                .padding(.top, 4)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 10) {
                GlassIconButton(symbol: "arrow.clockwise", help: "Refresh device info") { model.reload() }
                    .rotationEffect(.degrees(model.isLoading ? 180 : 0))
                    .animation(.smooth(duration: 0.6), value: model.isLoading)
                Text(model.device.serial)
                    .font(.caption.monospaced())
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }
        }
        .padding(26)
        .glassEffect(.regular, in: .rect(cornerRadius: 30))
    }
}

/// A stylised phone silhouette for the hero card.
struct PhoneGlyph: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.25, green: 0.9, blue: 0.72), Color(red: 0.1, green: 0.5, blue: 0.75), Color(red: 0.36, green: 0.3, blue: 0.85)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.35), lineWidth: 1.5)
            Capsule().fill(.black.opacity(0.35)).frame(width: 10, height: 10).offset(y: -52)
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white.opacity(0.92))
        }
        .frame(width: 72, height: 128)
        .shadow(color: .teal.opacity(0.35), radius: 18, y: 8)
        .rotationEffect(.degrees(-6))
    }
}

struct BatteryTile: View {
    var battery: Battery?

    var body: some View {
        GlassCard(title: "Battery", symbol: battery?.isCharging == true ? "battery.100percent.bolt" : "battery.75percent", tint: color) {
            if let b = battery {
                HStack(spacing: 18) {
                    RingGauge(value: Double(b.level) / 100, tint: color) {
                        VStack(spacing: 0) {
                            Text("\(b.level)%")
                                .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                            if b.isCharging {
                                Image(systemName: "bolt.fill").font(.caption).foregroundStyle(.yellow)
                            }
                        }
                    }
                    .frame(width: 88, height: 88)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(b.isCharging ? "Charging" : "On battery").font(.headline)
                        if let source = b.source { Text("Powered by \(source)").font(.callout).foregroundStyle(.secondary) }
                        if let t = b.temperature {
                            Label(String(format: "%.1f °C", t), systemImage: "thermometer.medium")
                                .font(.callout).foregroundStyle(t > 42 ? .orange : .secondary)
                        }
                    }
                }
            } else {
                Text("Unavailable").foregroundStyle(.secondary).frame(height: 88)
            }
        }
    }

    private var color: Color {
        guard let b = battery else { return .gray }
        if b.isCharging { return .green }
        return b.level <= 15 ? .red : b.level <= 35 ? .orange : .green
    }
}

struct CapacityTile: View {
    var title: String
    var symbol: String
    var tint: Color
    var capacity: Capacity?
    var caption: (Capacity) -> String

    var body: some View {
        GlassCard(title: title, symbol: symbol, tint: tint) {
            if let c = capacity {
                HStack(spacing: 18) {
                    RingGauge(value: c.fraction, tint: tint) {
                        Text("\(Int((c.fraction * 100).rounded()))%")
                            .font(.system(size: 19, weight: .bold, design: .rounded).monospacedDigit())
                    }
                    .frame(width: 88, height: 88)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(c.used.bytes) used").font(.headline)
                        Text("of \(c.total.bytes)").font(.callout).foregroundStyle(.secondary)
                        Text(caption(c)).font(.callout).foregroundStyle(tint)
                    }
                }
            } else {
                Text("Unavailable").foregroundStyle(.secondary).frame(height: 88)
            }
        }
    }
}

struct DisplayTile: View {
    var info: DeviceInfo

    var body: some View {
        GlassCard(title: "Display", symbol: "rectangle.portrait.fill", tint: .pink) {
            VStack(alignment: .leading, spacing: 6) {
                Text(info.screenSize?.replacingOccurrences(of: "x", with: " × ") ?? "—")
                    .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                Text("pixels").font(.callout).foregroundStyle(.secondary)
                if let d = info.density {
                    Label("\(d) dpi", systemImage: "circle.grid.3x3.fill").font(.callout).foregroundStyle(.pink)
                }
            }
            .frame(height: 88, alignment: .leading)
        }
    }
}

struct NetworkTile: View {
    @ObservedObject var model: OverviewModel
    var device: Device
    var info: DeviceInfo

    var body: some View {
        GlassCard(title: "Network", symbol: "wifi", tint: .teal) {
            VStack(alignment: .leading, spacing: 6) {
                Text(info.ipAddress ?? "Not on Wi-Fi")
                    .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                    .textSelection(.enabled)
                Text(device.isWireless ? "Connected over Wi-Fi" : "Connected over USB")
                    .font(.callout).foregroundStyle(.secondary)
                if !device.isWireless, info.ipAddress != nil {
                    Button {
                        model.enableWireless()
                    } label: {
                        if model.enablingWireless {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Go wireless", systemImage: "wifi.circle")
                        }
                    }
                    .glassButton()
                    .disabled(model.enablingWireless)
                    .help("Switches adb to TCP/IP on port 5555 and connects over Wi-Fi, so you can unplug the cable")
                }
            }
            .frame(height: 88, alignment: .leading)
        }
    }
}

struct SystemTile: View {
    var info: DeviceInfo

    var body: some View {
        GlassCard(title: "System", symbol: "gearshape.2.fill", tint: .indigo) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Android \(info.androidVersion)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(info.buildID)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .textSelection(.enabled)
                Label(info.manufacturer, systemImage: "building.2").font(.callout).foregroundStyle(.indigo)
            }
            .frame(height: 88, alignment: .leading)
        }
    }
}

struct ScreenshotCard: View {
    @ObservedObject var model: OverviewModel

    var body: some View {
        GlassCard(title: "Screen", symbol: "camera.viewfinder", tint: .orange) {
            HStack(spacing: 6) {
                if model.screenshot != nil {
                    GlassIconButton(symbol: "square.and.arrow.down", help: "Save screenshot…") { model.saveScreenshot() }
                    GlassIconButton(symbol: "doc.on.doc", help: "Copy screenshot") { model.copyScreenshot() }
                    GlassIconButton(symbol: "arrow.up.forward.app", help: "Open in Preview") { model.openScreenshot() }
                }
            }
        } content: {
            VStack(spacing: 14) {
                ZStack {
                    if let image = model.screenshot {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(.rect(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.2), lineWidth: 1))
                            .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                            .transition(.scale(scale: 0.92).combined(with: .opacity))
                            .onDrag { NSItemProvider(object: image) }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 34))
                                .foregroundStyle(.orange.gradient)
                            Text("Capture what's on the phone's screen")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 200)
                        .background(.primary.opacity(0.04), in: .rect(cornerRadius: 18))
                    }
                    if model.isCapturing {
                        ProgressView().controlSize(.large)
                    }
                }
                .frame(maxHeight: 460)

                Button {
                    model.capture()
                } label: {
                    Label(model.screenshot == nil ? "Take Screenshot" : "Take Another", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(model.isCapturing)
            }
        }
    }
}

struct ActionsCard: View {
    @ObservedObject var model: OverviewModel
    @ObservedObject var ui: OverviewUI

    var body: some View {
        GlassCard(title: "Quick Actions", symbol: "bolt.fill", tint: .yellow) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ActionTile(title: "Mirror Screen", subtitle: OverviewModel.scrcpyPath == nil ? "Needs scrcpy" : "Live window",
                           symbol: "rectangle.on.rectangle", tint: .teal) { model.mirror() }
                    .help("Opens a live, controllable mirror of the phone using scrcpy")
                ActionTile(title: "Open Link", subtitle: "In the phone's browser", symbol: "safari.fill", tint: .blue) { ui.askURL = true }
                ActionTile(title: "Type Text", subtitle: "Into the focused field", symbol: "keyboard.fill", tint: .purple) { ui.askText = true }
                ActionTile(title: "Restart", subtitle: "Reboot the device", symbol: "restart", tint: .orange) { ui.confirmReboot = .system }
                ActionTile(title: "Recovery", subtitle: "Boot into recovery", symbol: "lifepreserver.fill", tint: .pink) { ui.confirmReboot = .recovery }
                ActionTile(title: "Bootloader", subtitle: "Fastboot mode", symbol: "memorychip", tint: .red) { ui.confirmReboot = .bootloader }
            }
        }
    }
}

struct ActionTile: View {
    var title: String
    var subtitle: String
    var symbol: String
    var tint: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(tint.gradient, in: .rect(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .contentShape(Rectangle())
        }
        .glassButton()
        .buttonBorderShape(.roundedRectangle(radius: 16))
        .hoverLift(1.03)
    }
}
