import SwiftUI
import AppKit
import DroidKit

/// Alert / dialog state for the file browser.
final class FilesUI: ObservableObject {
    @Published var askFolder = false
    @Published var folderName = ""
    @Published var renaming: RemoteFile?
    @Published var renameText = ""
    @Published var deleting: [RemoteFile] = []
}

struct FilesView: View {
    @ObservedObject var model: FilesModel
    var apps: AppsModel
    @StateObject private var ui = FilesUI()

    var body: some View {
        VStack(spacing: 14) {
            header
            PlacesBar(model: model)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassEffect(.regular, in: .rect(cornerRadius: 24))
            statusBar
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 18)
        .dropDestination(for: URL.self) { urls, _ in
            model.upload(urls.filter(\.isFileURL))
            return true
        } isTargeted: { on in
            withAnimation(.smooth(duration: 0.2)) { model.isDropTargeted = on }
        }
        .overlay {
            if model.isDropTargeted {
                DropOverlay(title: "Drop to upload", subtitle: "Into \(FilesModel.short(model.path))", symbol: "arrow.up.doc.fill")
            }
        }
        .onAppear { model.loadIfNeeded() }
        .alert("New Folder", isPresented: $ui.askFolder) {
            TextField("Folder name", text: $ui.folderName)
            Button("Create") { model.makeFolder(named: ui.folderName) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("In \(FilesModel.short(model.path))")
        }
        .alert("Rename", isPresented: Binding(get: { ui.renaming != nil }, set: { if !$0 { ui.renaming = nil } })) {
            TextField("Name", text: $ui.renameText)
            Button("Rename") { if let f = ui.renaming { model.rename(f, to: ui.renameText) } }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(deleteTitle, isPresented: Binding(get: { !ui.deleting.isEmpty }, set: { if !$0 { ui.deleting = [] } })) {
            Button("Delete", role: .destructive) { model.delete(ui.deleting) }
        } message: {
            Text("Deleted files are removed from the device immediately. This can't be undone.")
        }
        .onKeyPress(.delete) {
            guard !model.selection.isEmpty else { return .ignored }
            ui.deleting = model.selectedFiles
            return .handled
        }
        .onKeyPress(.return) {
            guard !model.selection.isEmpty else { return .ignored }
            model.activate(ids: model.selection)
            return .handled
        }
    }

    private var deleteTitle: String {
        ui.deleting.count == 1 ? "Delete “\(ui.deleting[0].name)”?" : "Delete \(ui.deleting.count) items?"
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                GlassIconButton(symbol: "chevron.left", help: "Back", disabled: !model.canGoBack) { model.goBack() }
                GlassIconButton(symbol: "chevron.right", help: "Forward", disabled: !model.canGoForward) { model.goForward() }
            }
            Breadcrumbs(model: model)
            Spacer(minLength: 8)
            SearchField(text: $model.search, prompt: "Filter this folder", width: 190)
            Picker("Layout", selection: $model.layout) {
                Image(systemName: "list.bullet").tag(FilesModel.Layout.list)
                Image(systemName: "square.grid.2x2").tag(FilesModel.Layout.grid)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 84)
            .help("List or icon view")
            Menu {
                Toggle("Show Hidden Files", isOn: $model.showHidden)
                Divider()
                Button("New Folder…", systemImage: "folder.badge.plus") { ui.folderName = ""; ui.askFolder = true }
                Button("Refresh", systemImage: "arrow.clockwise") { model.reload() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 18, height: 18)
            }
            .menuIndicator(.hidden)
            .glassButton()
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .fixedSize()
            .help("More")
            Button {
                model.chooseAndUpload()
            } label: {
                Label("Upload", systemImage: "arrow.up.circle.fill")
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .help("Send files or folders from your Mac to this folder (⌘U). You can also drop them anywhere here.")
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if let error = model.error {
            EmptyState(symbol: "lock.fill", title: "Can't open this folder", message: error, tint: .orange) {
                HStack {
                    Button("Go to Internal Storage") { model.open("/sdcard") }.buttonStyle(.glassProminent)
                    if model.canGoBack { Button("Back") { model.goBack() }.glassButton() }
                }
            }
        } else if model.visible.isEmpty {
            if model.isLoading {
                ProgressView().controlSize(.large)
            } else if !model.search.isEmpty {
                EmptyState(symbol: "magnifyingglass", title: "No matches", message: "Nothing here matches “\(model.search)”.", tint: .blue)
            } else {
                EmptyState(symbol: "tray", title: "This folder is empty",
                           message: "Drop files from Finder here to upload them, or create a folder.", tint: .blue) {
                    Button("New Folder…", systemImage: "folder.badge.plus") { ui.folderName = ""; ui.askFolder = true }
                        .glassButton()
                }
            }
        } else if model.layout == .list {
            FileTable(model: model, menu: menu)
        } else {
            FileGrid(model: model, menu: menu)
        }
    }

    @ViewBuilder
    private func menu(_ ids: Set<String>) -> some View {
        let targets = model.files.filter { ids.contains($0.id) }
        if targets.isEmpty {
            Button("New Folder…", systemImage: "folder.badge.plus") { ui.folderName = ""; ui.askFolder = true }
            Button("Upload Files…", systemImage: "arrow.up.circle") { model.chooseAndUpload() }
            Button("Refresh", systemImage: "arrow.clockwise") { model.reload() }
        } else {
            if targets.count == 1, let f = targets.first {
                Button(f.isDirectory ? "Open" : "Open on Mac", systemImage: f.isDirectory ? "folder" : "eye") { model.activate(f) }
                if InstallPlanner.extensions.contains(f.fileExtension) {
                    Button("Install on Device", systemImage: "shippingbox") { model.install(f, apps: apps) }
                }
                Divider()
            }
            Button("Download to Downloads", systemImage: "arrow.down.circle") { model.download(targets) }
            Button("Download to…", systemImage: "folder") { model.chooseAndDownload(targets) }
            Divider()
            if targets.count == 1, let f = targets.first {
                Button("Rename…", systemImage: "pencil") { ui.renameText = f.name; ui.renaming = f }
                Button("Copy Path", systemImage: "doc.on.doc") { model.copyPath(f) }
            }
            Button("Delete…", systemImage: "trash", role: .destructive) { ui.deleting = targets }
        }
    }

    // MARK: Status bar

    private var statusBar: some View {
        HStack(spacing: 10) {
            if model.isLoading { ProgressView().controlSize(.small) }
            Text("\(model.visible.count) items · \(model.totalSize.bytes)")
                .contentTransition(.numericText())
            Spacer()
            if !model.selection.isEmpty {
                let selected = model.selectedFiles
                Text("\(selected.count) selected")
                    .foregroundStyle(.secondary)
                Button("Download", systemImage: "arrow.down.circle.fill") { model.download(selected) }
                    .glassButton()
                Button("Delete", systemImage: "trash") { ui.deleting = selected }
                    .buttonStyle(.glass)
                    .tint(.red)
            }
        }
        .font(.callout)
        .frame(height: 30)
        .animation(.smooth(duration: 0.2), value: model.selection.isEmpty)
    }
}

// MARK: - Pieces

private struct Breadcrumbs: View {
    @ObservedObject var model: FilesModel

    var body: some View {
        let crumbs = model.breadcrumbs
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(Array(crumbs.enumerated()), id: \.offset) { index, crumb in
                        if index > 0 {
                            Image(systemName: "chevron.compact.right")
                                .foregroundStyle(.tertiary)
                        }
                        Button {
                            model.open(crumb.path)
                        } label: {
                            Text(crumb.title)
                                .font(.system(size: index == crumbs.count - 1 ? 16 : 13,
                                              weight: index == crumbs.count - 1 ? .bold : .medium,
                                              design: .rounded))
                                .foregroundStyle(index == crumbs.count - 1 ? .primary : .secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(index)
                    }
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.never)
            .onChange(of: model.path) { _, _ in withAnimation { proxy.scrollTo(crumbs.count - 1, anchor: .trailing) } }
        }
        .frame(height: 38)
        .glassEffect(.regular, in: .capsule)
    }
}

private struct PlacesBar: View {
    @ObservedObject var model: FilesModel

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(FilesModel.places) { place in
                    let active = model.path == place.path
                    Button {
                        model.open(place.path)
                    } label: {
                        Label(place.title, systemImage: place.symbol)
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? Color.white : Color.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background {
                                if active { Capsule().fill(Color.accentColor.gradient) }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .glassEffect(active ? .regular.tint(.accentColor.opacity(0.4)) : .regular, in: .capsule)
                    .help(place.path)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.never)
    }
}

private struct FileTable<Menu: View>: View {
    @ObservedObject var model: FilesModel
    var menu: (Set<String>) -> Menu

    var body: some View {
        Table(model.visible, selection: $model.selection, sortOrder: $model.sortOrder) {
            TableColumn("Name", value: \.name, comparator: .localizedStandard) { file in
                HStack(spacing: 9) {
                    FileIcon(file: file, size: 15)
                    Text(file.name)
                        .lineLimit(1)
                        .foregroundStyle(file.isHidden ? .secondary : .primary)
                }
                .padding(.vertical, 3)
            }
            TableColumn("Size", value: \.size) { file in
                Text(file.isDirectory ? "—" : file.size.bytes)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 70, ideal: 90, max: 120)
            TableColumn("Modified", value: \.modified) { file in
                Text(file.modified, format: .dateTime.day().month(.abbreviated).year().hour().minute())
                    .foregroundStyle(.secondary)
            }
            .width(min: 120, ideal: 160, max: 200)
            TableColumn("Kind") { file in
                Text(FileKind.of(file).label)
                    .foregroundStyle(.secondary)
            }
            .width(min: 70, ideal: 100, max: 140)
        }
        .tableStyle(.inset)
        .scrollContentBackground(.hidden)
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: String.self) { ids in
            menu(ids)
        } primaryAction: { ids in
            model.activate(ids: ids)
        }
        .padding(8)
    }
}

private struct FileGrid<Menu: View>: View {
    @ObservedObject var model: FilesModel
    var menu: (Set<String>) -> Menu

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 150), spacing: 12)], spacing: 14) {
                ForEach(model.visible) { file in
                    FileTile(file: file, client: model.client, selected: model.selection.contains(file.id))
                        .onTapGesture(count: 2) { model.activate(file) }
                        .onTapGesture { select(file) }
                        .contextMenu {
                            menu(model.selection.contains(file.id) ? model.selection : [file.id])
                        }
                }
            }
            .padding(18)
        }
        .contextMenu { menu([]) }
        .background {
            Color.clear.contentShape(Rectangle()).onTapGesture { model.selection.removeAll() }
        }
    }

    private func select(_ file: RemoteFile) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if model.selection.contains(file.id) { model.selection.remove(file.id) } else { model.selection.insert(file.id) }
        } else if flags.contains(.shift), let anchor = model.visible.firstIndex(where: { model.selection.contains($0.id) }),
                  let target = model.visible.firstIndex(of: file) {
            let range = min(anchor, target)...max(anchor, target)
            model.selection = Set(model.visible[range].map(\.id))
        } else {
            model.selection = [file.id]
        }
    }
}

private struct FileTile: View {
    var file: RemoteFile
    var client: DeviceClient
    var selected: Bool

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                if FileKind.isThumbnailable(file) {
                    RemoteThumbnail(file: file, client: client)
                        .frame(width: 92, height: 92)
                        .clipShape(.rect(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.15)))
                        .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
                } else {
                    FileIcon(file: file, size: 44)
                }
            }
            .frame(width: 96, height: 96)
            VStack(spacing: 2) {
                Text(file.name)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background {
                        if selected { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.accentColor) }
                    }
                Text(file.isDirectory ? " " : file.size.bytes)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.16) : .clear)
        }
        .contentShape(.rect(cornerRadius: 16))
        .help(file.name)
    }
}
