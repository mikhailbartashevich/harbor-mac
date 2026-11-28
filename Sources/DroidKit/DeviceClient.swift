import Foundation

/// Operations on one connected device, all expressed as adb commands.
public struct DeviceClient: Sendable {
    public let adb: ADB
    public let serial: String

    public init(adb: ADB, serial: String) {
        self.adb = adb
        self.serial = serial
    }

    // MARK: Shell

    public func run(_ args: [String]) async throws -> CommandResult {
        try await adb.run(args, serial: serial)
    }

    @discardableResult
    public func shell(_ command: String) async throws -> CommandResult {
        try await adb.run(["shell", command], serial: serial)
    }

    /// Runs a shell command and returns stdout, throwing with stderr when it fails.
    @discardableResult
    public func shellText(_ command: String) async throws -> String {
        let r = try await shell(command)
        guard r.succeeded else { throw ADBError(r.message.isEmpty ? "Command failed (exit \(r.status))" : r.message) }
        return r.output
    }

    public func streamShell(_ command: String,
                            onLine: @escaping @Sendable (String, Bool) -> Void,
                            onExit: @escaping @Sendable (Int32) -> Void) throws -> StreamingProcess {
        try adb.stream(["shell", command], serial: serial, onLine: onLine, onExit: onExit)
    }

    // MARK: Overview

    public func info() async throws -> DeviceInfo {
        let script = """
        echo @@props
        getprop ro.product.manufacturer; getprop ro.product.model; getprop ro.build.version.release
        getprop ro.build.version.sdk; getprop ro.product.cpu.abi; getprop ro.build.display.id
        settings get global device_name 2>/dev/null || echo null
        echo @@battery; dumpsys battery 2>/dev/null
        echo @@storage; df -k /data 2>/dev/null
        echo @@memory; head -n 3 /proc/meminfo
        echo @@display; wm size 2>/dev/null; wm density 2>/dev/null
        echo @@network; ip -f inet addr show wlan0 2>/dev/null
        """
        return Parse.deviceInfo(try await shell(script).output)
    }

    public func screenshot() async throws -> Data {
        let r = try await run(["exec-out", "screencap", "-p"])
        guard r.stdout.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
            throw ADBError(r.message.isEmpty ? "The device didn't return a screenshot" : r.message)
        }
        return r.stdout
    }

    public func reboot(_ mode: RebootMode) async throws {
        let r = try await run(mode == .system ? ["reboot"] : ["reboot", mode.rawValue])
        guard r.succeeded else { throw ADBError(r.message) }
    }

    public func openURL(_ url: String) async throws {
        let out = try await shellText("am start -a android.intent.action.VIEW -d \(url.shellQuoted)")
        if out.contains("Error") { throw ADBError(out.trimmed) }
    }

    /// Types into the focused field on the phone. `input text` only handles ASCII.
    public func typeText(_ text: String) async throws {
        let escaped = text.replacingOccurrences(of: " ", with: "%s")
        try await shellText("input text \(escaped.shellQuoted)")
    }

    /// Switches a USB device to TCP/IP and connects to it over Wi-Fi.
    public func enableWirelessDebugging(ip: String, port: Int = 5555) async throws -> String {
        let r = try await run(["tcpip", String(port)])
        guard r.succeeded else { throw ADBError(r.message) }
        try await Task.sleep(for: .seconds(2))
        return try await adb.connect("\(ip):\(port)")
    }

    // MARK: Files

    public func list(_ directory: String) async throws -> [RemoteFile] {
        let cmd = "cd \(directory.shellQuoted) || exit 3; stat -L -c '%F|%s|%Y|%n' -- * .* 2>/dev/null; exit 0"
        let r = try await shell(cmd)
        if r.status == 3 {
            throw ADBError(r.errorOutput.localizedCaseInsensitiveContains("permission") ? "Permission denied" : "Can't open \(directory)")
        }
        guard r.succeeded else { throw ADBError(r.message) }
        return Parse.files(r.output, directory: directory)
    }

    public func makeDirectory(_ path: String) async throws {
        try await shellText("mkdir -p -- \(path.shellQuoted)")
    }

    public func delete(_ paths: [String]) async throws {
        guard !paths.isEmpty else { return }
        try await shellText("rm -rf -- " + paths.map(\.shellQuoted).joined(separator: " "))
    }

    public func move(_ from: String, to: String) async throws {
        try await shellText("mv -- \(from.shellQuoted) \(to.shellQuoted)")
    }

    /// Bytes currently at `path` (a folder's total via `du`). Used to show transfer progress.
    public func remoteSize(_ path: String) async -> Int64? {
        let q = path.shellQuoted
        guard let out = try? await shell("if [ -d \(q) ]; then du -sk \(q); else stat -c 'f%s' \(q); fi 2>/dev/null").output.trimmed,
              !out.isEmpty else { return nil }
        if out.hasPrefix("f") { return Int64(out.dropFirst()) }
        return out.split(whereSeparator: { $0 == "\t" || $0 == " " }).first.flatMap { Int64($0) }.map { $0 * 1024 }
    }

    public func push(_ local: URL, to remotePath: String) async throws {
        let r = try await run(["push", local.path, remotePath])
        guard r.succeeded else { throw ADBError(Self.syncError(r)) }
    }

    public func pull(_ remotePath: String, to local: URL) async throws {
        let r = try await run(["pull", "-a", remotePath, local.path])
        guard r.succeeded else { throw ADBError(Self.syncError(r)) }
    }

    private static func syncError(_ r: CommandResult) -> String {
        let text = r.message.replacingOccurrences(of: "adb: error: ", with: "")
        if text.contains("Permission denied") { return "Permission denied" }
        if text.contains("No space left") { return "Not enough free space" }
        if text.contains("Read-only file system") { return "That location is read-only" }
        return text.split(whereSeparator: \.isNewline).last.map(String.init) ?? "Transfer failed"
    }

    // MARK: Apps

    public func packages(system: Bool) async throws -> [AppPackage] {
        let out = try await shellText("pm list packages -f \(system ? "-s" : "-3")")
        return Parse.packages(out, isSystem: system)
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    public func details(_ package: String) async throws -> AppDetails {
        let q = package.shellQuoted
        let script = """
        dumpsys package \(q) | grep -E 'versionName=|versionCode=|firstInstallTime=|lastUpdateTime='
        echo @@paths
        for p in $(pm path \(q) | sed 's/^package://'); do echo "$p|$(stat -c %s "$p" 2>/dev/null)"; done
        """
        return Parse.appDetails(try await shell(script).output)
    }

    public func apkPaths(_ package: String) async throws -> [String] {
        try await shellText("pm path \(package.shellQuoted)")
            .split(whereSeparator: \.isNewline)
            .map { $0.replacingOccurrences(of: "package:", with: "").trimmed }
            .filter { !$0.isEmpty }
    }

    public func launch(_ package: String) async throws {
        let r = try await shell("monkey -p \(package.shellQuoted) -c android.intent.category.LAUNCHER 1")
        if (r.output + r.errorOutput).contains("No activities found") { throw ADBError("This app has no launcher screen") }
    }

    public func forceStop(_ package: String) async throws {
        try await shellText("am force-stop \(package.shellQuoted)")
    }

    public func clearData(_ package: String) async throws {
        let out = try await shellText("pm clear \(package.shellQuoted)")
        guard out.contains("Success") else { throw ADBError(out.trimmed.isEmpty ? "Couldn't clear data" : out.trimmed) }
    }

    public func openAppSettings(_ package: String) async throws {
        try await shellText("am start -a android.settings.APPLICATION_DETAILS_SETTINGS -d \("package:\(package)".shellQuoted)")
    }

    public func openStorePage(_ package: String) async throws {
        try await openURL("market://details?id=\(package)")
    }

    /// System apps can only be removed for the current user; user apps are fully uninstalled.
    public func uninstall(_ package: String, system: Bool) async throws {
        let r = system
            ? try await shell("pm uninstall --user 0 \(package.shellQuoted)")
            : try await run(["uninstall", package])
        let text = r.output + r.errorOutput
        guard text.contains("Success") else { throw ADBError(Parse.installFailure(text)) }
    }

    /// Installs `.apk` files (several = one split app) or `.apks` / `.xapk` / `.apkm` bundles.
    public func install(_ files: [URL], options: InstallOptions, stage: @Sendable (String) -> Void = { _ in }) async throws {
        var apks: [URL] = []
        var obbFolders: [URL] = []
        var scratch: [URL] = []
        defer { scratch.forEach { try? FileManager.default.removeItem(at: $0) } }

        for file in files {
            if file.pathExtension.lowercased() == "apk" { apks.append(file); continue }
            stage("Unpacking \(file.lastPathComponent)…")
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("harbor-\(UUID().uuidString)")
            scratch.append(dir)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let r = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/unzip"), ["-q", "-o", file.path, "-d", dir.path])
            guard r.succeeded else { throw ADBError("Couldn't unpack \(file.lastPathComponent)") }
            apks += LocalFS.files(in: dir, withExtension: "apk")
            let obb = dir.appendingPathComponent("Android/obb")
            if FileManager.default.fileExists(atPath: obb.path) { obbFolders.append(obb) }
        }
        guard !apks.isEmpty else { throw ADBError("No APK found inside") }

        var args = [apks.count == 1 ? "install" : "install-multiple", "-r"]
        if options.allowDowngrade { args.append("-d") }
        if options.grantPermissions { args.append("-g") }
        args += apks.map(\.path)
        stage(apks.count == 1 ? "Installing…" : "Installing \(apks.count) split APKs…")
        let r = try await run(args)
        let text = r.output + "\n" + r.errorOutput
        guard r.succeeded, text.contains("Success") else { throw ADBError(Parse.installFailure(text)) }

        for folder in obbFolders {
            stage("Copying game data…")
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for item in items { try await push(item, to: "/sdcard/Android/obb/\(item.lastPathComponent)") }
        }
    }
}

/// Decides which dropped files belong to one install.
public enum InstallPlanner {
    public static let extensions: Set<String> = ["apk", "apks", "xapk", "apkm"]

    public static func groups(_ urls: [URL]) -> [[URL]] {
        let supported = urls.filter { extensions.contains($0.pathExtension.lowercased()) }
        let apks = supported.filter { $0.pathExtension.lowercased() == "apk" }
        let bundles = supported.filter { $0.pathExtension.lowercased() != "apk" }
        var groups = bundles.map { [$0] }
        let looksSplit = apks.count > 1 && apks.contains {
            let n = $0.lastPathComponent.lowercased()
            return n.hasPrefix("split_") || n.hasPrefix("config.") || n.contains(".config.")
        }
        if looksSplit { groups.append(apks) } else { groups += apks.map { [$0] } }
        return groups
    }
}
