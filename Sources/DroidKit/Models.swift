import Foundation

public struct Device: Identifiable, Hashable, Sendable {
    public enum State: String, Sendable {
        case device, unauthorized, offline, recovery, sideload, bootloader, authorizing, connecting, host, rescue
        case noPermissions = "no permissions"
        case unknown
    }

    public var serial: String
    public var state: State
    public var model: String?
    public var product: String?
    public var deviceCode: String?
    public var transportID: String?

    public init(serial: String, state: State, model: String? = nil, product: String? = nil, deviceCode: String? = nil, transportID: String? = nil) {
        self.serial = serial
        self.state = state
        self.model = model
        self.product = product
        self.deviceCode = deviceCode
        self.transportID = transportID
    }

    public var id: String { serial }
    public var isReady: Bool { state == .device }
    /// TCP (`192.168.1.5:5555`) or mDNS-TLS (`adb-XYZ._adb-tls-connect._tcp`) transport.
    public var isWireless: Bool { serial.contains(":") || serial.contains("._adb-tls-connect") }
    public var displayName: String { model?.replacingOccurrences(of: "_", with: " ") ?? serial }
}

public struct RemoteFile: Identifiable, Hashable, Sendable {
    public var name: String
    public var path: String
    public var isDirectory: Bool
    public var size: Int64
    public var modified: Date

    public init(name: String, path: String, isDirectory: Bool, size: Int64, modified: Date) {
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
        self.size = size
        self.modified = modified
    }

    public var id: String { path }
    public var isHidden: Bool { name.hasPrefix(".") }
    public var fileExtension: String { (name as NSString).pathExtension.lowercased() }
}

public struct AppPackage: Identifiable, Hashable, Sendable {
    public var packageName: String
    public var apkPath: String
    public var isSystem: Bool

    public init(packageName: String, apkPath: String, isSystem: Bool) {
        self.packageName = packageName
        self.apkPath = apkPath
        self.isSystem = isSystem
    }

    public var id: String { packageName }
    public var displayName: String { Self.prettyName(packageName) }

    private static let noise: Set<String> = [
        "com", "org", "net", "io", "me", "co", "app", "apps", "android", "google", "www", "mobile",
        "ru", "de", "uk", "fr", "jp", "cn", "kr", "pl", "us", "eu", "inc", "ltd", "llc",
    ]

    /// A readable title guessed from the package name (labels need aapt, which adb lacks):
    /// `org.telegram.messenger` → "Telegram Messenger", `com.google.android.youtube` → "Youtube".
    public static func prettyName(_ package: String) -> String {
        let parts = package.split(separator: ".").map(String.init)
        var meaningful = parts.filter { !noise.contains($0.lowercased()) }
        if meaningful.isEmpty { meaningful = Array(parts.suffix(1)) }
        return meaningful.suffix(2)
            .flatMap { $0.split(whereSeparator: { $0 == "_" || $0 == "-" }) }
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}

public struct AppDetails: Sendable, Equatable {
    public var versionName: String?
    public var versionCode: String?
    public var minSdk: String?
    public var targetSdk: String?
    public var firstInstall: String?
    public var lastUpdate: String?
    public var apks: [(path: String, size: Int64)]

    public init(versionName: String? = nil, versionCode: String? = nil, minSdk: String? = nil, targetSdk: String? = nil,
                firstInstall: String? = nil, lastUpdate: String? = nil, apks: [(path: String, size: Int64)] = []) {
        self.versionName = versionName
        self.versionCode = versionCode
        self.minSdk = minSdk
        self.targetSdk = targetSdk
        self.firstInstall = firstInstall
        self.lastUpdate = lastUpdate
        self.apks = apks
    }

    public var totalSize: Int64 { apks.reduce(0) { $0 + $1.size } }

    public static func == (a: AppDetails, b: AppDetails) -> Bool {
        a.versionName == b.versionName && a.versionCode == b.versionCode && a.apks.map(\.path) == b.apks.map(\.path)
    }
}

public struct Capacity: Sendable, Equatable {
    public var total: Int64
    public var used: Int64
    public init(total: Int64, used: Int64) { self.total = total; self.used = used }
    public var free: Int64 { max(0, total - used) }
    public var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

public struct Battery: Sendable, Equatable {
    public var level: Int
    public var isCharging: Bool
    public var source: String?
    public var temperature: Double?
    public init(level: Int, isCharging: Bool, source: String? = nil, temperature: Double? = nil) {
        self.level = level
        self.isCharging = isCharging
        self.source = source
        self.temperature = temperature
    }
}

public struct DeviceInfo: Sendable, Equatable {
    public var manufacturer = ""
    public var model = ""
    public var deviceName: String?
    public var androidVersion = ""
    public var sdk = ""
    public var abi = ""
    public var buildID = ""
    public var battery: Battery?
    public var storage: Capacity?
    public var memory: Capacity?
    public var screenSize: String?
    public var density: String?
    public var ipAddress: String?

    public init() {}

    /// What the owner calls the phone, falling back to the marketing model name.
    public var title: String { deviceName ?? model }
}

public struct MDNSService: Sendable, Equatable {
    public var name: String
    public var type: String
    public var address: String
    public init(name: String, type: String, address: String) {
        self.name = name
        self.type = type
        self.address = address
    }
    public var isPairing: Bool { type.contains("pairing") }
    public var isConnect: Bool { type.contains("connect") }
    public var host: String { address.split(separator: ":").first.map(String.init) ?? address }
}

public struct InstallOptions: Sendable {
    public var allowDowngrade: Bool
    public var grantPermissions: Bool
    public init(allowDowngrade: Bool = false, grantPermissions: Bool = false) {
        self.allowDowngrade = allowDowngrade
        self.grantPermissions = grantPermissions
    }
}

public enum RebootMode: String, Sendable, CaseIterable {
    case system, recovery, bootloader
    public var title: String {
        switch self {
        case .system: "Restart"
        case .recovery: "Recovery"
        case .bootloader: "Bootloader"
        }
    }
}
