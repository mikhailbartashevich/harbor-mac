import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DroidKit

@MainActor
final class AppsModel: ObservableObject {
    private unowned let app: AppModel
    let client: DeviceClient

    @Published var showSystem = false { didSet { selected = nil; reload() } }
    @Published private(set) var packages: [AppPackage] = [] { didSet { recompute() } }
    @Published private(set) var filtered: [AppPackage] = []
    @Published var search = "" { didSet { recompute() } }
    @Published var selected: String? { didSet { if oldValue != selected { loadDetails() } } }
    @Published private(set) var details: AppDetails?
    @Published private(set) var detailsLoading = false
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?
    @Published var allowDowngrade = UserDefaults.standard.bool(forKey: "allowDowngrade") {
        didSet { UserDefaults.standard.set(allowDowngrade, forKey: "allowDowngrade") }
    }
    @Published var grantPermissions = UserDefaults.standard.bool(forKey: "grantPermissions") {
        didSet { UserDefaults.standard.set(grantPermissions, forKey: "grantPermissions") }
    }
    @Published var isDropTargeted = false
    /// Packages that just arrived, highlighted in the list.
    @Published private(set) var fresh: Set<String> = []

    private var loaded = false
    private var detailsTask: Task<Void, Never>?

    init(app: AppModel, client: DeviceClient) {
        self.app = app
        self.client = client
    }

    var selectedPackage: AppPackage? { packages.first { $0.packageName == selected } }

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        reload()
    }

    func reload() {
        let system = showSystem
        isLoading = true
        Task {
            do {
                let list = try await client.packages(system: system)
                guard system == showSystem else { return }
                withAnimation(.smooth(duration: 0.25)) { packages = list; error = nil }
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }

    private func recompute() {
        filtered = search.isEmpty ? packages : packages.filter {
            $0.packageName.localizedCaseInsensitiveContains(search) || $0.displayName.localizedCaseInsensitiveContains(search)
        }
    }

    private func loadDetails() {
        detailsTask?.cancel()
        details = nil
        guard let pkg = selected else { return }
        detailsLoading = true
        detailsTask = Task {
            let d = try? await client.details(pkg)
            guard !Task.isCancelled, selected == pkg else { return }
            withAnimation(.smooth(duration: 0.25)) { details = d }
            detailsLoading = false
        }
    }

    // MARK: Install

    func chooseAndInstall() {
        let panel = NSOpenPanel()
        panel.title = "Install on the device"
        panel.prompt = "Install"
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = InstallPlanner.extensions.compactMap { UTType(filenameExtension: $0) }
        guard panel.runModal() == .OK else { return }
        install(panel.urls)
    }

    func install(_ urls: [URL]) {
        let groups = InstallPlanner.groups(urls)
        guard !groups.isEmpty else { app.toast("Only .apk, .apks, .xapk and .apkm files can be installed", .error); return }
        let options = InstallOptions(allowDowngrade: allowDowngrade, grantPermissions: grantPermissions)
        let client = client
        for group in groups {
            let title = group.count == 1 ? group[0].lastPathComponent : "\(group[0].lastPathComponent) + \(group.count - 1) splits"
            app.transfers.enqueue(.install, title: title, detail: "Waiting…") { [weak self] handle in
                let before = Set(((try? await client.packages(system: false)) ?? []).map(\.packageName))
                try await client.install(group, options: options) { stage in
                    Task { @MainActor in handle.setDetail(stage) }
                }
                handle.setDetail("Installed")
                let after = (try? await client.packages(system: false)) ?? []
                let added = after.first { !before.contains($0.packageName) }
                self?.didInstall(added, fileName: group[0].lastPathComponent, list: after)
            }
        }
    }

    private func didInstall(_ added: AppPackage?, fileName: String, list: [AppPackage]) {
        if !showSystem { withAnimation(.smooth) { packages = list } }
        if let added {
            app.toast("Installed \(added.displayName)")
            _ = withAnimation(.spring(duration: 0.5, bounce: 0.3)) { fresh.insert(added.packageName) }
            if !showSystem { selected = added.packageName }
        } else {
            app.toast("Installed \(fileName)")
            loadDetails()
        }
    }

    // MARK: App actions

    private func perform(_ done: String?, _ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
                if let done { app.toast(done) }
            } catch { app.fail(error) }
        }
    }

    func launch(_ p: AppPackage) { perform("Opened \(p.displayName) on the device") { try await self.client.launch(p.packageName) } }
    func forceStop(_ p: AppPackage) { perform("Stopped \(p.displayName)") { try await self.client.forceStop(p.packageName) } }
    func openSettings(_ p: AppPackage) { perform(nil) { try await self.client.openAppSettings(p.packageName) } }
    func openStore(_ p: AppPackage) { perform(nil) { try await self.client.openStorePage(p.packageName) } }
    func clearData(_ p: AppPackage) { perform("Cleared data of \(p.displayName)") { try await self.client.clearData(p.packageName) } }

    func uninstall(_ p: AppPackage) {
        perform(nil) {
            try await self.client.uninstall(p.packageName, system: p.isSystem)
            self.app.toast("Removed \(p.displayName)")
            withAnimation(.smooth(duration: 0.3)) {
                self.packages.removeAll { $0.packageName == p.packageName }
                if self.selected == p.packageName { self.selected = nil }
            }
        }
    }

    func copyPackageName(_ p: AppPackage) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(p.packageName, forType: .string)
        app.toast("Package name copied", .info)
    }

    /// Pulls the APK (or every split, into a folder) to ~/Downloads.
    func extract(_ p: AppPackage) {
        let client = client
        let version = details?.versionName.map { "-\($0)" } ?? ""
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let size = details?.totalSize ?? 0
        app.transfers.enqueue(.download, title: "\(p.displayName).apk", detail: "to Downloads", total: size) { [weak self] handle in
            let paths = try await client.apkPaths(p.packageName)
            guard !paths.isEmpty else { throw ADBError("No APK found for \(p.packageName)") }
            let dest: URL
            if paths.count == 1 {
                dest = LocalFS.unique(downloads.appendingPathComponent("\(p.packageName)\(version).apk"))
                let tracker = handle.track { LocalFS.size(of: dest) }
                defer { tracker.cancel() }
                try await client.pull(paths[0], to: dest)
            } else {
                dest = LocalFS.unique(downloads.appendingPathComponent("\(p.packageName)\(version)"))
                try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
                let tracker = handle.track { LocalFS.size(of: dest) }
                defer { tracker.cancel() }
                for path in paths {
                    try await client.pull(path, to: dest.appendingPathComponent((path as NSString).lastPathComponent))
                }
            }
            handle.setResult(dest)
            NSWorkspace.shared.activateFileViewerSelecting([dest])
            self?.app.toast(paths.count == 1 ? "Saved APK to Downloads" : "Saved \(paths.count) split APKs to Downloads")
        }
    }
}
