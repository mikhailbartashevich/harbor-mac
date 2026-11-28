import SwiftUI
import CoreImage.CIFilterBuiltins
import DroidKit

/// Wireless debugging: QR pairing (mDNS discovery), 6-digit code pairing and plain `adb connect`.
@MainActor
final class PairingModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case qr = "QR Code", code = "Pairing Code", connect = "IP Address"
        var id: String { rawValue }
    }

    enum Status: Equatable {
        case idle, waiting, working(String), success(String), failure(String)
    }

    @Published var mode: Mode = .qr { didSet { modeChanged() } }
    @Published private(set) var status: Status = .idle
    @Published var pairAddress = ""
    @Published var pairCode = ""
    @Published var connectAddress = UserDefaults.standard.string(forKey: "lastConnectAddress") ?? ""
    @Published private(set) var qr = PairingQR()
    @Published private(set) var qrImage: NSImage?

    private unowned let app: AppModel
    private var scanTask: Task<Void, Never>?

    init(app: AppModel) {
        self.app = app
        qrImage = Self.render(qr.payload)
    }

    var isBusy: Bool { if case .working = status { true } else { false } }

    func appear() { modeChanged() }
    func disappear() { scanTask?.cancel(); scanTask = nil }

    func regenerate() {
        qr = PairingQR()
        qrImage = Self.render(qr.payload)
        modeChanged()
    }

    private func modeChanged() {
        scanTask?.cancel()
        scanTask = nil
        status = .idle
        if mode == .qr { startScanning() }
    }

    private func startScanning() {
        guard let adb = app.adb else { return }
        status = .waiting
        let qr = qr
        scanTask = Task {
            while !Task.isCancelled {
                let services = await adb.mdnsServices()
                if let service = services.first(where: { $0.isPairing && $0.name == qr.serviceName }) {
                    await pair(adb: adb, address: service.address, code: qr.password)
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func pairWithCode() {
        guard let adb = app.adb else { return }
        let address = pairAddress.trimmed, code = pairCode.filter(\.isNumber)
        guard !address.isEmpty, code.count == 6 else { status = .failure("Enter the IP address & port and the 6-digit code shown on the phone"); return }
        Task { await pair(adb: adb, address: address, code: code) }
    }

    private func pair(adb: ADB, address: String, code: String) async {
        status = .working("Pairing with \(address)…")
        do {
            try await adb.pair(address, code: code)
            status = .working("Paired. Connecting…")
            let host = address.split(separator: ":").first.map(String.init) ?? address
            // adb usually auto-connects via mDNS; nudge it if the device hasn't shown up.
            for _ in 0..<8 {
                try? await Task.sleep(for: .seconds(1))
                await app.refreshDevices()
                if app.devices.contains(where: { $0.isReady && $0.isWireless }) { break }
                if let svc = await adb.mdnsServices().first(where: { $0.isConnect && $0.host == host }) {
                    _ = try? await adb.connect(svc.address)
                }
            }
            await app.refreshDevices()
            status = .success("Connected wirelessly")
            app.toast("Paired over Wi-Fi")
        } catch {
            status = .failure(error.localizedDescription)
            if mode == .qr { regenerateLater() }
        }
    }

    private func regenerateLater() {
        Task {
            try? await Task.sleep(for: .seconds(3))
            if mode == .qr, case .failure = status { regenerate() }
        }
    }

    func connect() {
        guard let adb = app.adb else { return }
        var address = connectAddress.trimmed
        guard !address.isEmpty else { return }
        if !address.contains(":") { address += ":5555" }
        UserDefaults.standard.set(address, forKey: "lastConnectAddress")
        status = .working("Connecting to \(address)…")
        Task {
            do {
                try await adb.connect(address)
                await app.refreshDevices()
                status = .success("Connected to \(address)")
                app.toast("Connected to \(address)")
            } catch {
                status = .failure(error.localizedDescription)
            }
        }
    }

    private static func render(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: output.extent.width / 2, height: output.extent.height / 2))
    }
}
