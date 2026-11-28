import SwiftUI
import AppKit
import DroidKit

/// App-wide state: the adb binary, connected devices, selection, notifications and transfers.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published private(set) var adb: ADB?
    @Published private(set) var adbVersion: String?
    @Published private(set) var devices: [Device] = []
    @Published private(set) var didLoadDevices = false
    @Published var selectedSerial: String?
    @Published var section: Section = .overview
    @Published var toasts: [Toast] = []
    @Published var showPairing = false
    /// Friendly names (“Mikhail's Pixel”) learnt from each device's overview.
    @Published var names: [String: String] = [:]
    /// Window theme; applied app-wide (sheets, menus, alerts) through NSApp.appearance.
    @Published var appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
            applyAppearance()
        }
    }

    let transfers = TransferCenter()
    private var sessions: [String: DeviceSession] = [:]
    private var pollTask: Task<Void, Never>?
    private var pendingInstall: [URL] = []

    var customADBPath: String {
        get { UserDefaults.standard.string(forKey: "adbPath") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "adbPath") }
    }

    var selectedDevice: Device? { devices.first { $0.serial == selectedSerial } }
    var selectedSession: DeviceSession? { selectedDevice.flatMap(session(for:)) }

    func name(for device: Device) -> String { names[device.serial] ?? device.displayName }

    func session(for device: Device) -> DeviceSession? {
        guard let adb, device.isReady else { return nil }
        if let s = sessions[device.serial] { return s }
        let s = DeviceSession(app: self, client: DeviceClient(adb: adb, serial: device.serial), device: device)
        sessions[device.serial] = s
        return s
    }

    // MARK: Lifecycle

    func applyAppearance() {
        switch appearance {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    func start() {
        guard pollTask == nil else { return }
        applyAppearance()
        locateADB()
        pollTask = Task { [weak self] in
            if let adb = self?.adb {
                _ = try? await adb.run(["start-server"])
                self?.adbVersion = await adb.version()
            }
            while !Task.isCancelled {
                await self?.refreshDevices()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func locateADB() {
        adb = ADB.locate(custom: customADBPath).map(ADB.init)
    }

    func chooseADB() {
        let panel = NSOpenPanel()
        panel.title = "Choose the adb executable"
        panel.message = "Usually ~/Library/Android/sdk/platform-tools/adb or /opt/homebrew/bin/adb"
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customADBPath = url.path
        retryADB()
    }

    func retryADB() {
        pollTask?.cancel()
        pollTask = nil
        start()
        if adb == nil { toast("adb still not found", .error) }
    }

    func refreshDevices() async {
        guard let adb, let list = try? await adb.devices() else { return }
        if list != devices {
            withAnimation(.smooth(duration: 0.35)) { devices = list }
            let alive = Set(list.filter(\.isReady).map(\.serial))
            sessions = sessions.filter { alive.contains($0.key) }
        }
        didLoadDevices = true
        if selectedDevice == nil {
            selectedSerial = list.first(where: \.isReady)?.serial ?? list.first?.serial
        }
        if !pendingInstall.isEmpty, let session = selectedSession {
            session.apps.install(pendingInstall)
            pendingInstall = []
        }
    }

    func select(_ device: Device) {
        withAnimation(.smooth(duration: 0.3)) { selectedSerial = device.serial }
    }

    func restartADB() {
        guard let adb else { return }
        toast("Restarting adb…", .info)
        Task {
            await adb.restartServer()
            await refreshDevices()
        }
    }

    func disconnect(_ device: Device) {
        guard let adb else { return }
        Task {
            await adb.disconnect(device.serial)
            await refreshDevices()
            toast("Disconnected \(name(for: device))", .info)
        }
    }

    // MARK: Actions from menus / Finder

    /// Files opened with Harbor from Finder, or chosen via ⌘I.
    func install(_ urls: [URL]) {
        if let session = selectedSession {
            section = .apps
            session.apps.install(urls)
        } else {
            pendingInstall = urls
            toast("Connect a device — the install will start automatically", .info)
        }
    }

    func chooseAndInstall() {
        guard let session = selectedSession else { toast("Connect a device first", .error); return }
        section = .apps
        session.apps.chooseAndInstall()
    }

    // MARK: Toasts

    func toast(_ text: String, _ style: Toast.Style = .success) {
        let t = Toast(text: text, style: style)
        withAnimation(.spring(duration: 0.45, bounce: 0.3)) {
            toasts.append(t)
            if toasts.count > 3 { toasts.removeFirst() }
        }
        Task {
            try? await Task.sleep(for: .seconds(style == .error ? 6 : 3.5))
            withAnimation(.smooth(duration: 0.3)) { toasts.removeAll { $0.id == t.id } }
        }
    }

    func fail(_ error: Error) {
        if error is CancellationError { return }
        toast(error.localizedDescription, .error)
    }
}
