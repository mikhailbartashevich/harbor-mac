import SwiftUI
import AppKit
import DroidKit

@MainActor
final class FilesModel: ObservableObject {
    enum Layout: String { case list, grid }

    struct Place: Identifiable {
        let title: String
        let symbol: String
        let path: String
        var id: String { path }
    }

    static let places: [Place] = [
        Place(title: "Internal", symbol: "internaldrive.fill", path: "/sdcard"),
        Place(title: "Download", symbol: "arrow.down.circle.fill", path: "/sdcard/Download"),
        Place(title: "Camera", symbol: "camera.fill", path: "/sdcard/DCIM/Camera"),
        Place(title: "Pictures", symbol: "photo.fill", path: "/sdcard/Pictures"),
        Place(title: "Documents", symbol: "doc.fill", path: "/sdcard/Documents"),
        Place(title: "Movies", symbol: "film.fill", path: "/sdcard/Movies"),
        Place(title: "Music", symbol: "music.note", path: "/sdcard/Music"),
        Place(title: "Root", symbol: "cpu", path: "/"),
    ]

    private unowned let app: AppModel
    let client: DeviceClient

    @Published private(set) var path = "/sdcard"
    @Published private(set) var files: [RemoteFile] = [] { didSet { recompute() } }
    @Published private(set) var visible: [RemoteFile] = []
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?
    @Published var selection = Set<String>()
    @Published var sortOrder = [KeyPathComparator(\RemoteFile.name, comparator: .localizedStandard)] { didSet { recompute() } }
    @Published var showHidden = UserDefaults.standard.bool(forKey: "showHidden") {
        didSet { UserDefaults.standard.set(showHidden, forKey: "showHidden"); recompute() }
    }
    @Published var search = "" { didSet { recompute() } }
    @Published var layout = Layout(rawValue: UserDefaults.standard.string(forKey: "filesLayout") ?? "") ?? .list {
        didSet { UserDefaults.standard.set(layout.rawValue, forKey: "filesLayout") }
    }
    @Published var isDropTargeted = false

    private var backStack: [String] = []
    private var forwardStack: [String] = []
    private var loadTask: Task<Void, Never>?
    private var loaded = false

    init(app: AppModel, client: DeviceClient) {
        self.app = app
        self.client = client
    }

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }
    var canGoUp: Bool { path != "/" }
    var selectedFiles: [RemoteFile] { files.filter { selection.contains($0.id) } }

    var totalSize: Int64 { visible.filter { !$0.isDirectory }.reduce(0) { $0 + $1.size } }

    /// Path segments for the breadcrumb bar; `/sdcard` is shown as “Internal storage”.
    var breadcrumbs: [(title: String, path: String)] {
        var crumbs: [(String, String)] = []
        var rest = path
        if path == "/sdcard" || path.hasPrefix("/sdcard/") {
            crumbs.append(("Internal storage", "/sdcard"))
            rest = String(path.dropFirst("/sdcard".count))
        } else {
            crumbs.append(("Device", "/"))
        }
        var current = crumbs[0].1
        for part in rest.split(separator: "/") {
            current = Parse.join(current, String(part))
            crumbs.append((String(part), current))
        }
        return crumbs
    }

    // MARK: Navigation

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        reload()
    }

    func open(_ newPath: String) {
        guard newPath != path else { reload(); return }
        backStack.append(path)
        forwardStack.removeAll()
        navigate(to: newPath)
    }

    func goBack() {
        guard let p = backStack.popLast() else { return }
        forwardStack.append(path)
        navigate(to: p)
    }

    func goForward() {
        guard let p = forwardStack.popLast() else { return }
        backStack.append(path)
        navigate(to: p)
    }

    func goUp() {
        guard canGoUp else { return }
        open(Parse.parent(of: path))
    }

    private func navigate(to newPath: String) {
        path = newPath
        selection.removeAll()
        search = ""
        reload()
    }

    func reload(keepSelection: Bool = false) {
        loadTask?.cancel()
        let target = path
        if !keepSelection { selection.removeAll() }
        isLoading = true
        loadTask = Task {
            do {
                let list = try await client.list(target)
                guard !Task.isCancelled, target == path else { return }
                withAnimation(.smooth(duration: 0.25)) {
                    files = list
                    error = nil
                }
                selection = selection.intersection(list.map(\.id))
            } catch {
                guard !Task.isCancelled, target == path else { return }
                files = []
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }

    private func recompute() {
        var list = showHidden ? files : files.filter { !$0.isHidden }
        if !search.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(search) } }
        list.sort(using: sortOrder)
        visible = list.filter(\.isDirectory) + list.filter { !$0.isDirectory }
    }

    /// Double-click: folders open, everything else is previewed on the Mac.
    func activate(_ file: RemoteFile) {
        if file.isDirectory { open(file.path) } else { preview(file) }
    }

    func activate(ids: Set<String>) {
        let targets = files.filter { ids.contains($0.id) }
        if targets.count == 1, let f = targets.first { activate(f) } else { targets.filter { !$0.isDirectory }.forEach(preview) }
    }

    // MARK: Transfers

    func upload(_ urls: [URL]) {
        let dir = path
        let client = client
        for url in urls {
            let dest = Parse.join(dir, url.lastPathComponent)
            let total = LocalFS.size(of: url)
            app.transfers.enqueue(.upload, title: url.lastPathComponent, detail: "to \(Self.short(dir))", total: total) { [weak self] handle in
                let tracker = handle.track { await client.remoteSize(dest) }
                defer { tracker.cancel() }
                // Folders go to the parent so an existing folder of the same name is merged, not nested.
                try await client.push(url, to: LocalFS.isDirectory(url) ? dir : dest)
                if let self, self.path == dir { self.reload(keepSelection: true) }
            }
        }
    }

    func chooseAndUpload() {
        let panel = NSOpenPanel()
        panel.title = "Upload to \(Self.short(path))"
        panel.prompt = "Upload"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        guard panel.runModal() == .OK else { return }
        upload(panel.urls)
    }

    func download(_ targets: [RemoteFile], to folder: URL? = nil) {
        let folder = folder ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        for f in targets {
            enqueueDownload(f, to: LocalFS.unique(folder.appendingPathComponent(f.name))) { [weak self] url in
                if targets.count == 1 { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                self?.app.toast("Saved \(f.name) to \(folder.lastPathComponent)")
            }
        }
    }

    func chooseAndDownload(_ targets: [RemoteFile]) {
        let panel = NSOpenPanel()
        panel.title = "Save \(targets.count == 1 ? targets[0].name : "\(targets.count) items") to…"
        panel.prompt = "Save Here"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        download(targets, to: url)
    }

    func preview(_ file: RemoteFile) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Harbor Preview/\(UUID().uuidString.prefix(8))")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        enqueueDownload(file, to: dir.appendingPathComponent(file.name)) { url in
            NSWorkspace.shared.open(url)
        }
    }

    private func enqueueDownload(_ file: RemoteFile, to dest: URL, then: @escaping @MainActor (URL) -> Void) {
        let client = client
        app.transfers.enqueue(.download, title: file.name, detail: "to \(dest.deletingLastPathComponent().lastPathComponent)",
                              total: file.isDirectory ? 0 : file.size) { handle in
            if file.isDirectory, let size = await client.remoteSize(file.path) { handle.setTotal(size) }
            let tracker = handle.track { LocalFS.size(of: dest) }
            defer { tracker.cancel() }
            try await client.pull(file.path, to: dest)
            handle.setResult(dest)
            then(dest)
        }
    }

    // MARK: Editing

    func makeFolder(named name: String) {
        let name = name.trimmed
        guard !name.isEmpty, !name.contains("/") else { app.toast("Folder names can't be empty or contain “/”", .error); return }
        let target = Parse.join(path, name)
        Task {
            do {
                try await client.makeDirectory(target)
                reload()
                selection = [target]
            } catch { app.fail(error) }
        }
    }

    func rename(_ file: RemoteFile, to newName: String) {
        let newName = newName.trimmed
        guard !newName.isEmpty, newName != file.name else { return }
        guard !newName.contains("/") else { app.toast("Names can't contain “/”", .error); return }
        let target = Parse.join(Parse.parent(of: file.path), newName)
        Task {
            do {
                try await client.move(file.path, to: target)
                reload()
                selection = [target]
            } catch { app.fail(error) }
        }
    }

    func delete(_ targets: [RemoteFile]) {
        Task {
            do {
                try await client.delete(targets.map(\.path))
                app.toast(targets.count == 1 ? "Deleted \(targets[0].name)" : "Deleted \(targets.count) items")
                reload()
            } catch { app.fail(error) }
        }
    }

    func copyPath(_ file: RemoteFile) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(file.path, forType: .string)
        app.toast("Path copied", .info)
    }

    func install(_ file: RemoteFile, apps: AppsModel) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Harbor Install/\(UUID().uuidString.prefix(8))")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        enqueueDownload(file, to: dir.appendingPathComponent(file.name)) { url in
            apps.install([url])
        }
    }

    static func short(_ path: String) -> String {
        if path == "/sdcard" { return "Internal storage" }
        return path.hasPrefix("/sdcard/") ? String(path.dropFirst("/sdcard/".count)) : path
    }
}
