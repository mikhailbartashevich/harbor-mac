import Foundation

/// The host-side `adb` binary: server-level commands (devices, pairing, connecting).
public final class ADB: Sendable {
    public let executable: URL

    public init(executable: URL) { self.executable = executable }

    /// Finds adb: an explicit path, `$ANDROID_HOME`, the Android Studio SDK, Homebrew, then `$PATH`.
    public static func locate(custom: String? = nil) -> URL? {
        var candidates: [String] = []
        if let custom, !custom.isEmpty { candidates.append((custom as NSString).expandingTildeInPath) }
        let env = ProcessInfo.processInfo.environment
        for key in ["ANDROID_HOME", "ANDROID_SDK_ROOT"] {
            if let root = env[key] { candidates.append(root + "/platform-tools/adb") }
        }
        candidates += [
            NSHomeDirectory() + "/Library/Android/sdk/platform-tools/adb",
            "/opt/homebrew/bin/adb",
            "/usr/local/bin/adb",
            "/opt/homebrew/share/android-commandlinetools/platform-tools/adb",
        ]
        for dir in (env["PATH"] ?? "").split(separator: ":") { candidates.append(dir + "/adb") }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    func arguments(_ args: [String], serial: String?) -> [String] {
        if let serial { return ["-s", serial] + args }
        return args
    }

    public func run(_ args: [String], serial: String? = nil) async throws -> CommandResult {
        try await ProcessRunner.run(executable, arguments(args, serial: serial))
    }

    public func stream(_ args: [String], serial: String? = nil,
                       onLine: @escaping @Sendable (String, Bool) -> Void,
                       onExit: @escaping @Sendable (Int32) -> Void) throws -> StreamingProcess {
        try StreamingProcess(executable: executable, arguments: arguments(args, serial: serial), onLine: onLine, onExit: onExit)
    }

    public func version() async -> String? {
        guard let r = try? await run(["version"]) else { return nil }
        return Parse.match(#"Version (\S+)"#, r.output) ?? Parse.match(#"version (\S+)"#, r.output)
    }

    public func devices() async throws -> [Device] {
        let r = try await run(["devices", "-l"])
        guard r.succeeded else { throw ADBError(r.message) }
        return Parse.devices(r.output)
    }

    public func restartServer() async {
        _ = try? await run(["kill-server"])
        _ = try? await run(["start-server"])
    }

    /// `adb connect host:port`. adb exits 0 even on failure, so the text decides.
    @discardableResult
    public func connect(_ address: String) async throws -> String {
        let r = try await run(["connect", address])
        let text = r.message
        guard text.contains("connected to") else { throw ADBError(text.isEmpty ? "Couldn't connect to \(address)" : text) }
        return text
    }

    @discardableResult
    public func pair(_ address: String, code: String) async throws -> String {
        let r = try await run(["pair", address, code])
        let text = (r.output + "\n" + r.errorOutput).trimmed
        guard text.contains("Successfully paired") else {
            throw ADBError(text.isEmpty ? "Pairing failed" : text.replacingOccurrences(of: "error: ", with: "").capitalizedFirst)
        }
        return text
    }

    public func disconnect(_ serial: String) async {
        _ = try? await run(["disconnect", serial])
    }

    public func mdnsServices() async -> [MDNSService] {
        guard let r = try? await run(["mdns", "services"]) else { return [] }
        return Parse.mdns(r.output)
    }
}

/// QR payload Android's “Pair device with QR code” screen understands.
public struct PairingQR: Sendable {
    public let serviceName: String
    public let password: String

    public init() {
        let alphabet = Array("abcdefghijkmnpqrstuvwxyz23456789")
        func random(_ n: Int) -> String { String((0..<n).map { _ in alphabet.randomElement()! }) }
        serviceName = "studio-" + random(10)
        password = random(12)
    }

    public var payload: String { "WIFI:T:ADB;S:\(serviceName);P:\(password);;" }
}
