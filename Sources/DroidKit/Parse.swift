import Foundation

/// Pure parsers for adb / Android shell output. Kept free of I/O so they're easy to test.
public enum Parse {
    /// `adb devices -l`
    public static func devices(_ text: String) -> [Device] {
        text.split(whereSeparator: \.isNewline).compactMap { raw -> Device? in
            let line = String(raw)
            if line.hasPrefix("List of") || line.hasPrefix("*") || line.trimmed.isEmpty { return nil }
            let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard tokens.count >= 2 else { return nil }
            let state: Device.State = tokens[1] == "no" ? .noPermissions : Device.State(rawValue: tokens[1]) ?? .unknown
            var device = Device(serial: tokens[0], state: state)
            for token in tokens.dropFirst(2) {
                let kv = token.split(separator: ":", maxSplits: 1).map(String.init)
                guard kv.count == 2 else { continue }
                switch kv[0] {
                case "model": device.model = kv[1]
                case "product": device.product = kv[1]
                case "device": device.deviceCode = kv[1]
                case "transport_id": device.transportID = kv[1]
                default: break
                }
            }
            return device
        }
    }

    /// Lines of `stat -L -c '%F|%s|%Y|%n'` run inside `directory`.
    public static func files(_ text: String, directory: String) -> [RemoteFile] {
        text.split(separator: "\n").compactMap { line -> RemoteFile? in
            let parts = line.split(separator: "|", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count == 4 else { return nil }
            let name = String(parts[3])
            guard !name.isEmpty, name != ".", name != ".." else { return nil }
            return RemoteFile(
                name: name,
                path: join(directory, name),
                isDirectory: parts[0] == "directory",
                size: Int64(parts[1]) ?? 0,
                modified: Date(timeIntervalSince1970: TimeInterval(parts[2]) ?? 0)
            )
        }
    }

    public static func join(_ directory: String, _ name: String) -> String {
        directory.hasSuffix("/") ? directory + name : directory + "/" + name
    }

    public static func parent(of path: String) -> String {
        let p = (path as NSString).deletingLastPathComponent
        return p.isEmpty ? "/" : p
    }

    /// `pm list packages -f` → `package:/data/app/…/base.apk=com.example`
    public static func packages(_ text: String, isSystem: Bool) -> [AppPackage] {
        text.split(whereSeparator: \.isNewline).compactMap { raw -> AppPackage? in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("package:"), let eq = line.lastIndex(of: "=") else { return nil }
            let path = String(line[line.index(line.startIndex, offsetBy: 8)..<eq])
            let name = String(line[line.index(after: eq)...])
            guard !name.isEmpty else { return nil }
            return AppPackage(packageName: name, apkPath: path, isSystem: isSystem)
        }
    }

    /// Output of the details script: filtered `dumpsys package`, then `@@paths` and `path|size` lines.
    public static func appDetails(_ text: String) -> AppDetails {
        let parts = text.components(separatedBy: "@@paths")
        let dump = parts[0]
        var details = AppDetails(
            versionName: match(#"versionName=(\S+)"#, dump),
            versionCode: match(#"versionCode=(\d+)"#, dump),
            minSdk: match(#"minSdk=(\d+)"#, dump),
            targetSdk: match(#"targetSdk=(\d+)"#, dump),
            firstInstall: match(#"firstInstallTime=([^\n]+)"#, dump)?.trimmed,
            lastUpdate: match(#"lastUpdateTime=([^\n]+)"#, dump)?.trimmed
        )
        if parts.count > 1 {
            details.apks = parts[1].split(whereSeparator: \.isNewline).compactMap { line -> (path: String, size: Int64)? in
                let kv = line.split(separator: "|", omittingEmptySubsequences: false)
                guard let path = kv.first, !path.isEmpty else { return nil }
                return (String(path), kv.count > 1 ? Int64(String(kv[1]).trimmed) ?? 0 : 0)
            }
        }
        return details
    }

    /// The overview script: sections introduced by `@@name` lines.
    public static func deviceInfo(_ text: String) -> DeviceInfo {
        var sections: [String: [String]] = [:]
        var current = ""
        for line in text.components(separatedBy: "\n") {
            if line.hasPrefix("@@") { current = String(line.dropFirst(2)).trimmed; continue }
            sections[current, default: []].append(line)
        }
        var info = DeviceInfo()
        let props = sections["props"] ?? []
        func prop(_ i: Int) -> String { i < props.count ? props[i].trimmed : "" }
        info.manufacturer = prop(0).capitalizedFirst
        info.model = prop(1)
        info.androidVersion = prop(2)
        info.sdk = prop(3)
        info.abi = prop(4)
        info.buildID = prop(5)
        let name = prop(6)
        info.deviceName = (name.isEmpty || name == "null") ? nil : name
        info.battery = battery((sections["battery"] ?? []).joined(separator: "\n"))
        info.storage = df((sections["storage"] ?? []).joined(separator: "\n"))
        info.memory = meminfo((sections["memory"] ?? []).joined(separator: "\n"))
        let display = (sections["display"] ?? []).joined(separator: "\n")
        info.screenSize = match(#"Override size:\s*(\d+x\d+)"#, display) ?? match(#"Physical size:\s*(\d+x\d+)"#, display)
        info.density = match(#"Override density:\s*(\d+)"#, display) ?? match(#"Physical density:\s*(\d+)"#, display)
        info.ipAddress = match(#"inet (\d+\.\d+\.\d+\.\d+)"#, (sections["network"] ?? []).joined(separator: "\n"))
        return info
    }

    /// `dumpsys battery`
    public static func battery(_ text: String) -> Battery? {
        guard let level = match(#"level:\s*(\d+)"#, text).flatMap(Int.init) else { return nil }
        let status = match(#"status:\s*(\d+)"#, text).flatMap(Int.init)
        var source: String?
        for (key, label) in [("AC", "Charger"), ("USB", "USB"), ("Wireless", "Wireless"), ("Dock", "Dock")]
        where match(key + #" powered:\s*(\w+)"#, text) == "true" { source = label; break }
        let temp = match(#"temperature:\s*(\d+)"#, text).flatMap(Double.init).map { $0 / 10 }
        return Battery(level: level, isCharging: status == 2 || (status != 5 && source != nil), source: source, temperature: temp)
    }

    /// `df -k <path>` — the last row, in 1K blocks.
    public static func df(_ text: String) -> Capacity? {
        let rows = text.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("Filesystem") }
        guard let row = rows.last else { return nil }
        let cols = row.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard cols.count >= 4, let total = Int64(cols[1]), let used = Int64(cols[2]) else { return nil }
        return Capacity(total: total * 1024, used: used * 1024)
    }

    /// Head of `/proc/meminfo`.
    public static func meminfo(_ text: String) -> Capacity? {
        guard let total = match(#"MemTotal:\s*(\d+)"#, text).flatMap(Int64.init) else { return nil }
        let available = match(#"MemAvailable:\s*(\d+)"#, text).flatMap(Int64.init)
            ?? match(#"MemFree:\s*(\d+)"#, text).flatMap(Int64.init) ?? 0
        return Capacity(total: total * 1024, used: (total - available) * 1024)
    }

    /// `adb mdns services`
    public static func mdns(_ text: String) -> [MDNSService] {
        text.split(whereSeparator: \.isNewline).compactMap { raw in
            let cols = raw.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard cols.count >= 3, cols[1].hasPrefix("_adb") else { return nil }
            return MDNSService(name: cols[0], type: cols[1], address: cols[2])
        }
    }

    /// Turns `adb install` failures into something a person can act on.
    public static func installFailure(_ text: String) -> String {
        let hints: [String: String] = [
            "INSTALL_FAILED_UPDATE_INCOMPATIBLE": "A copy signed with a different key is already installed. Uninstall it first.",
            "INSTALL_FAILED_VERSION_DOWNGRADE": "A newer version is already installed. Turn on “Allow downgrade” to replace it.",
            "INSTALL_FAILED_INSUFFICIENT_STORAGE": "The device is out of storage space.",
            "INSTALL_FAILED_OLDER_SDK": "This app needs a newer version of Android.",
            "INSTALL_FAILED_NO_MATCHING_ABIS": "This APK isn't built for this device's processor.",
            "INSTALL_FAILED_USER_RESTRICTED": "The phone blocked the install. Enable “Install via USB” in Developer options, or accept the prompt on screen.",
            "INSTALL_FAILED_ALREADY_EXISTS": "The app is already installed.",
            "INSTALL_FAILED_INVALID_APK": "The APK is damaged or incomplete.",
            "INSTALL_PARSE_FAILED_NOT_APK": "That file isn't a valid APK.",
            "INSTALL_PARSE_FAILED_NO_CERTIFICATES": "The APK isn't signed.",
            "INSTALL_FAILED_TEST_ONLY": "This is a test-only build; it can't be installed normally.",
            "INSTALL_FAILED_MISSING_SPLIT": "This app is split into several APKs. Drop all of them together, or use an .apks/.xapk bundle.",
            "INSTALL_FAILED_DEPRECATED_SDK_VERSION": "This app targets a very old Android version that this device refuses to install.",
            "INSTALL_FAILED_VERIFICATION_FAILURE": "Play Protect or package verification rejected the app.",
            "INSTALL_FAILED_ABORTED": "The install was cancelled on the phone.",
        ]
        if let code = match(#"\[?((?:INSTALL|DELETE)_[A-Z_]+)"#, text) {
            return hints[code] ?? code.replacingOccurrences(of: "_", with: " ").capitalized
        }
        let lines = text.split(whereSeparator: \.isNewline).map { String($0).trimmed }.filter { !$0.isEmpty }
        return lines.last ?? "Install failed"
    }

    /// Splits a command line like a shell would (quotes and backslashes), for host `adb …` commands.
    public static func arguments(_ line: String) -> [String] {
        var args: [String] = []
        var current = ""
        var quote: Character?
        var escaping = false
        var hasToken = false
        for ch in line {
            if escaping { current.append(ch); escaping = false; continue }
            if ch == "\\" && quote != "'" { escaping = true; hasToken = true; continue }
            if let q = quote {
                if ch == q { quote = nil } else { current.append(ch) }
                continue
            }
            if ch == "'" || ch == "\"" { quote = ch; hasToken = true; continue }
            if ch == " " || ch == "\t" {
                if hasToken { args.append(current); current = ""; hasToken = false }
                continue
            }
            current.append(ch); hasToken = true
        }
        if hasToken { args.append(current) }
        return args
    }

    public static func match(_ pattern: String, _ text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
