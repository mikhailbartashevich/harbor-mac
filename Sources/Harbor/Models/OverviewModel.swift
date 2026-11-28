import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DroidKit

@MainActor
final class OverviewModel: ObservableObject {
    private unowned let app: AppModel
    let client: DeviceClient
    let device: Device

    @Published private(set) var info: DeviceInfo?
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?
    @Published private(set) var screenshot: NSImage?
    @Published private(set) var isCapturing = false
    @Published private(set) var enablingWireless = false
    private var screenshotData: Data?
    private var loaded = false

    init(app: AppModel, client: DeviceClient, device: Device) {
        self.app = app
        self.client = client
        self.device = device
    }

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        reload()
    }

    func reload() {
        isLoading = true
        Task {
            do {
                let i = try await client.info()
                withAnimation(.smooth(duration: 0.4)) { info = i; error = nil }
                app.names[client.serial] = i.title
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }

    // MARK: Screenshot

    func capture() {
        guard !isCapturing else { return }
        isCapturing = true
        Task {
            do {
                let data = try await client.screenshot()
                screenshotData = data
                withAnimation(.spring(duration: 0.55, bounce: 0.25)) { screenshot = NSImage(data: data) }
            } catch { app.fail(error) }
            isCapturing = false
        }
    }

    private var screenshotName: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "\(info?.title ?? device.displayName) \(f.string(from: Date())).png"
    }

    func saveScreenshot() {
        guard let data = screenshotData else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = screenshotName
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url)
            app.toast("Screenshot saved")
        } catch { app.fail(error) }
    }

    func copyScreenshot() {
        guard let screenshot else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([screenshot])
        app.toast("Screenshot copied", .info)
    }

    func openScreenshot() {
        guard let data = screenshotData else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(screenshotName)
        try? data.write(to: url)
        NSWorkspace.shared.open(url)
    }

    // MARK: Device actions

    func reboot(_ mode: RebootMode) {
        Task {
            do {
                try await client.reboot(mode)
                app.toast(mode == .system ? "Restarting the device…" : "Rebooting into \(mode.title.lowercased())…", .info)
            } catch { app.fail(error) }
        }
    }

    func openURL(_ text: String) {
        var url = text.trimmed
        guard !url.isEmpty else { return }
        if !url.contains("://") { url = "https://" + url }
        Task {
            do {
                try await client.openURL(url)
                app.toast("Opened on the device")
            } catch { app.fail(error) }
        }
    }

    func typeText(_ text: String) {
        guard !text.isEmpty else { return }
        Task {
            do {
                try await client.typeText(text)
                app.toast("Text sent")
            } catch { app.fail(error) }
        }
    }

    /// Works even before the overview has loaded (e.g. when started from the pairing sheet).
    func enableWireless() {
        guard !enablingWireless else { return }
        enablingWireless = true
        Task {
            do {
                let ip: String? = if let known = info?.ipAddress { known } else { try await client.info().ipAddress }
                guard let ip else { throw ADBError("The device isn't on Wi-Fi") }
                _ = try await client.enableWirelessDebugging(ip: ip)
                app.toast("Connected over Wi-Fi at \(ip) — you can unplug the cable")
                await app.refreshDevices()
            } catch { app.fail(error) }
            enablingWireless = false
        }
    }

    static var scrcpyPath: String? {
        ["/opt/homebrew/bin/scrcpy", "/usr/local/bin/scrcpy"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Opens a live mirror window with scrcpy when it's installed.
    func mirror() {
        guard let path = Self.scrcpyPath else {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("brew install scrcpy", forType: .string)
            app.toast("Screen mirroring uses scrcpy. “brew install scrcpy” is copied — run it in Terminal.", .info)
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["-s", client.serial, "--window-title", info?.title ?? device.displayName]
        var env = ProcessInfo.processInfo.environment
        env["ADB"] = client.adb.executable.path
        env["PATH"] = (env["PATH"] ?? "") + ":/opt/homebrew/bin:/usr/local/bin"
        process.environment = env
        do {
            try process.run()
            app.toast("Starting screen mirror…", .info)
        } catch { app.fail(error) }
    }
}
