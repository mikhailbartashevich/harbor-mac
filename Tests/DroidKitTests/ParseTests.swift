import Foundation
import Testing
@testable import DroidKit

@Suite struct DeviceParsingTests {
    @Test func testParsesUsbWirelessAndUnauthorized() {
        let text = """
        * daemon started successfully
        List of devices attached
        R58M12ABCDE            device usb:1-1 product:beyond1lteeea model:SM_G973F device:beyond1 transport_id:3
        192.168.1.40:5555      device product:shiba model:Pixel_8 device:shiba transport_id:4
        0123456789ABCDEF       unauthorized usb:1-2 transport_id:5

        """
        let devices = Parse.devices(text)
        #expect(devices.count == 3)
        #expect(devices[0].displayName == "SM G973F")
        #expect(devices[0].isReady && !devices[0].isWireless)
        #expect(devices[1].isWireless)
        #expect(devices[1].transportID == "4")
        #expect(devices[2].state == .unauthorized)
    }
}

@Suite struct FileParsingTests {
    @Test func testParsesStatLinesAndSkipsDotEntries() {
        let text = "directory|3452|1700000000|DCIM\nregular file|1048576|1700000100|My | Photo.jpg\ndirectory|4096|0|.\ndirectory|4096|0|..\n"
        let files = Parse.files(text, directory: "/sdcard")
        #expect(files.count == 2)
        #expect(files[0].isDirectory && files[0].path == "/sdcard/DCIM")
        #expect(files[1].name == "My | Photo.jpg")
        #expect(files[1].size == 1_048_576)
        #expect(files[1].fileExtension == "jpg")
        #expect(Parse.join("/", "sdcard") == "/sdcard")
        #expect(Parse.parent(of: "/sdcard") == "/")
    }
}

@Suite struct PackageParsingTests {
    @Test func testParsesPathsWithEqualsSigns() {
        let text = "package:/data/app/~~abc==/org.telegram.messenger-x1==/base.apk=org.telegram.messenger\npackage:/system/app/Chrome/Chrome.apk=com.android.chrome\n"
        let pkgs = Parse.packages(text, isSystem: false)
        #expect(pkgs.map(\.packageName) == ["org.telegram.messenger", "com.android.chrome"])
        #expect(pkgs[0].apkPath == "/data/app/~~abc==/org.telegram.messenger-x1==/base.apk")
    }

    @Test func testPrettyNames() {
        #expect(AppPackage.prettyName("org.telegram.messenger") == "Telegram Messenger")
        #expect(AppPackage.prettyName("com.google.android.youtube") == "Youtube")
        #expect(AppPackage.prettyName("com.android.chrome") == "Chrome")
        #expect(AppPackage.prettyName("com.whatsapp") == "Whatsapp")
    }

    @Test func testDetails() {
        let text = """
            versionCode=4321 minSdk=26 targetSdk=34
            versionName=10.2.1
            firstInstallTime=2024-01-02 10:00:00
            lastUpdateTime=2024-05-06 11:00:00
        @@paths
        /data/app/x/base.apk|1000
        /data/app/x/split_config.arm64_v8a.apk|500
        """
        let d = Parse.appDetails(text)
        #expect(d.versionName == "10.2.1")
        #expect(d.versionCode == "4321")
        #expect(d.targetSdk == "34")
        #expect(d.lastUpdate == "2024-05-06 11:00:00")
        #expect(d.apks.count == 2)
        #expect(d.totalSize == 1500)
    }
}

@Suite struct DeviceInfoParsingTests {
    @Test func testOverviewScript() {
        let text = """
        @@props
        google
        Pixel 8
        15
        35
        arm64-v8a
        AP4A.250105.002
        Mikhail's Pixel
        @@battery
        Current Battery Service state:
          AC powered: false
          USB powered: true
          Wireless powered: false
          status: 2
          level: 76
          temperature: 312
        @@storage
        Filesystem     1K-blocks     Used Available Use% Mounted on
        /dev/block/dm-48 115276412 60123456 55021212  53% /data
        @@memory
        MemTotal:        7841212 kB
        MemFree:          201212 kB
        MemAvailable:    3141212 kB
        @@display
        Physical size: 1080x2400
        Physical density: 420
        @@network
        34: wlan0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500
            inet 192.168.1.40/24 brd 192.168.1.255 scope global wlan0
        """
        let info = Parse.deviceInfo(text)
        #expect(info.manufacturer == "Google")
        #expect(info.title == "Mikhail's Pixel")
        #expect(info.androidVersion == "15" && info.sdk == "35")
        #expect(info.battery == Battery(level: 76, isCharging: true, source: "USB", temperature: 31.2))
        #expect(info.storage?.total == Int64(115_276_412) * 1024)
        #expect(info.memory?.used == Int64(7_841_212 - 3_141_212) * 1024)
        #expect(info.screenSize == "1080x2400" && info.density == "420")
        #expect(info.ipAddress == "192.168.1.40")
    }

    @Test func testUnsetDeviceName() {
        let info = Parse.deviceInfo("@@props\nsamsung\nSM-S918B\n14\n34\narm64-v8a\nUP1A\nnull\n")
        #expect(info.deviceName == nil)
        #expect(info.title == "SM-S918B")
    }
}

@Suite struct MiscParsingTests {
    @Test func testMdns() {
        let text = "List of discovered mdns services\nstudio-abc\t_adb-tls-pairing._tcp\t192.168.1.40:37011\nadb-XYZ-1\t_adb-tls-connect._tcp\t192.168.1.40:41231\n"
        let s = Parse.mdns(text)
        #expect(s.count == 2)
        #expect(s[0].isPairing && s[0].name == "studio-abc")
        #expect(s[1].isConnect && s[1].host == "192.168.1.40")
    }

    @Test func testInstallFailure() {
        #expect(Parse.installFailure("adb: failed to install a.apk: Failure [INSTALL_FAILED_VERSION_DOWNGRADE: Downgrade detected]").contains("newer version"))
        #expect(Parse.installFailure("Failure [INSTALL_FAILED_SOMETHING_NEW]") == "Install Failed Something New")
    }

    @Test func testArgumentSplitting() {
        #expect(Parse.arguments(#"install -r "My App.apk" it\'s"#) == ["install", "-r", "My App.apk", "it's"])
        #expect(Parse.arguments("shell  ls   ''") == ["shell", "ls", ""])
    }

    @Test func testShellQuoting() {
        #expect("it's".shellQuoted == #"'it'\''s'"#)
    }

    @Test func testInstallGrouping() {
        let split = [URL(fileURLWithPath: "/t/base.apk"), URL(fileURLWithPath: "/t/split_config.arm64_v8a.apk")]
        #expect(InstallPlanner.groups(split).count == 1)
        let separate = [URL(fileURLWithPath: "/t/a.apk"), URL(fileURLWithPath: "/t/b.apk"), URL(fileURLWithPath: "/t/c.xapk"), URL(fileURLWithPath: "/t/notes.txt")]
        #expect(InstallPlanner.groups(separate).count == 3)
    }
}
