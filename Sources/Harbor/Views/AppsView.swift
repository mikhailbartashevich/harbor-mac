import SwiftUI
import AppKit
import DroidKit

final class AppsUI: ObservableObject {
    @Published var confirmUninstall: AppPackage?
    @Published var confirmClear: AppPackage?
}

struct AppsView: View {
    @ObservedObject var model: AppsModel
    @StateObject private var ui = AppsUI()

    var body: some View {
        VStack(spacing: 16) {
            PageHeader(title: "Apps", subtitle: subtitle) {
                HStack(spacing: 10) {
                    SearchField(text: $model.search, prompt: "Search apps", width: 180)
                    Picker("Show", selection: $model.showSystem) {
                        Text("Installed").tag(false)
                        Text("System").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    GlassIconButton(symbol: "arrow.clockwise", help: "Reload the app list") { model.reload() }
                    Menu {
                        Toggle("Allow Downgrade", isOn: $model.allowDowngrade)
                        Toggle("Grant All Permissions", isOn: $model.grantPermissions)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 18, height: 18)
                    }
                    .menuIndicator(.hidden)
                    .glassButton()
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .fixedSize()
                    .help("Install options: replace a newer version, or grant every runtime permission on install")
                    Button {
                        model.chooseAndInstall()
                    } label: {
                        Label("Install", systemImage: "plus.circle.fill")
                            .fixedSize()
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .help("Install .apk, split APKs, .apks, .xapk or .apkm bundles (⌘I). You can also drop them here.")
                }
            }

            HStack(alignment: .top, spacing: 16) {
                AppList(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .glassEffect(.regular, in: .rect(cornerRadius: 24))
                AppInspector(model: model, ui: ui)
                    .frame(width: 330)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 18)
        .dropDestination(for: URL.self) { urls, _ in
            model.install(urls)
            return true
        } isTargeted: { on in
            withAnimation(.smooth(duration: 0.2)) { model.isDropTargeted = on }
        }
        .overlay {
            if model.isDropTargeted {
                DropOverlay(title: "Drop to install", subtitle: ".apk · split APKs · .apks · .xapk · .apkm", symbol: "shippingbox.fill")
            }
        }
        .onAppear { model.loadIfNeeded() }
        .confirmationDialog("Uninstall \(ui.confirmUninstall?.displayName ?? "")?",
                            isPresented: Binding(get: { ui.confirmUninstall != nil }, set: { if !$0 { ui.confirmUninstall = nil } })) {
            if let p = ui.confirmUninstall {
                Button(p.isSystem ? "Remove for This User" : "Uninstall", role: .destructive) { model.uninstall(p) }
            }
        } message: {
            if ui.confirmUninstall?.isSystem == true {
                Text("System apps are removed only for the current user and can be restored with “cmd package install-existing”.")
            } else {
                Text("The app and all its data will be removed from the device.")
            }
        }
        .confirmationDialog("Clear all data of \(ui.confirmClear?.displayName ?? "")?",
                            isPresented: Binding(get: { ui.confirmClear != nil }, set: { if !$0 { ui.confirmClear = nil } })) {
            if let p = ui.confirmClear {
                Button("Clear Data", role: .destructive) { model.clearData(p) }
            }
        } message: {
            Text("Accounts, settings, databases and cached files are deleted — like a fresh install.")
        }
    }

    private var subtitle: String {
        if model.isLoading && model.packages.isEmpty { return "Loading…" }
        let kind = model.showSystem ? "system apps" : "installed apps"
        return model.search.isEmpty ? "\(model.packages.count) \(kind)" : "\(model.filtered.count) of \(model.packages.count) \(kind)"
    }
}

private struct AppList: View {
    @ObservedObject var model: AppsModel

    var body: some View {
        if let error = model.error {
            EmptyState(symbol: "exclamationmark.triangle", title: "Couldn't list apps", message: error, tint: .orange) {
                Button("Try Again") { model.reload() }.glassButton()
            }
        } else if model.filtered.isEmpty {
            if model.isLoading {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !model.search.isEmpty {
                EmptyState(symbol: "magnifyingglass", title: "No apps match", message: "Try another name or package id.", tint: .orange)
            } else {
                EmptyState(symbol: "shippingbox", title: "No apps yet", message: "Drop an APK here to install your first one.", tint: .orange)
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(model.filtered) { pkg in
                            AppRow(pkg: pkg, selected: model.selected == pkg.packageName, fresh: model.fresh.contains(pkg.packageName))
                                .id(pkg.packageName)
                                .onTapGesture { model.selected = pkg.packageName }
                                .contextMenu {
                                    Button("Open on Device", systemImage: "play.fill") { model.launch(pkg) }
                                    Button("Force Stop", systemImage: "stop.fill") { model.forceStop(pkg) }
                                    Button("Extract APK", systemImage: "arrow.down.doc") { model.extract(pkg) }
                                    Divider()
                                    Button("Copy Package Name", systemImage: "doc.on.doc") { model.copyPackageName(pkg) }
                                }
                        }
                    }
                    .padding(10)
                }
                .onChange(of: model.selected) { _, id in
                    if let id { withAnimation(.smooth) { proxy.scrollTo(id, anchor: .center) } }
                }
            }
        }
    }
}

private struct AppRow: View {
    var pkg: AppPackage
    var selected: Bool
    var fresh: Bool

    var body: some View {
        HStack(spacing: 12) {
            Monogram(text: pkg.displayName, seed: pkg.packageName, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(pkg.displayName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    if fresh {
                        Text("NEW")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.green.gradient, in: .capsule)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Text(pkg.packageName)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.2) : .clear)
        }
        .contentShape(.rect(cornerRadius: 12))
    }
}

private struct AppInspector: View {
    @ObservedObject var model: AppsModel
    @ObservedObject var ui: AppsUI

    var body: some View {
        if let pkg = model.selectedPackage {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        Monogram(text: pkg.displayName, seed: pkg.packageName, size: 76)
                            .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
                        Text(pkg.displayName)
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                        Text(pkg.packageName)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .multilineTextAlignment(.center)
                        if let v = model.details?.versionName {
                            Chip(text: "v\(v)", symbol: "tag.fill", tint: .orange)
                        }
                    }
                    .padding(.top, 6)

                    Button {
                        model.launch(pkg)
                    } label: {
                        Label("Open on Device", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        InspectorButton(title: "Force Stop", symbol: "stop.circle") { model.forceStop(pkg) }
                        InspectorButton(title: "App Info", symbol: "info.circle") { model.openSettings(pkg) }
                            .help("Opens this app's settings page on the phone")
                        InspectorButton(title: "Play Store", symbol: "bag") { model.openStore(pkg) }
                        InspectorButton(title: "Extract APK", symbol: "arrow.down.doc") { model.extract(pkg) }
                            .help("Copies the installed APK (with splits) to your Downloads folder")
                        InspectorButton(title: "Clear Data", symbol: "eraser") { ui.confirmClear = pkg }
                        InspectorButton(title: pkg.isSystem ? "Remove" : "Uninstall", symbol: "trash", tint: .red) { ui.confirmUninstall = pkg }
                    }

                    DetailsList(details: model.details, loading: model.detailsLoading)
                }
                .padding(18)
            }
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
            .id(pkg.packageName)
            .transition(.opacity)
        } else {
            EmptyState(symbol: "hand.tap", title: "Select an app",
                       message: "See its version and size, open it on the phone, pull its APK or uninstall it.",
                       tint: .orange)
                .glassEffect(.regular, in: .rect(cornerRadius: 24))
        }
    }
}

private struct InspectorButton: View {
    var title: String
    var symbol: String
    var tint: Color = .primary
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                Text(title).font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .glassButton()
        .buttonBorderShape(.roundedRectangle(radius: 14))
    }
}

private struct DetailsList: View {
    var details: AppDetails?
    var loading: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let d = details {
                row("Version", d.versionName)
                row("Version code", d.versionCode)
                row("Target SDK", d.targetSdk.map { "API \($0)" })
                row("Min SDK", d.minSdk.map { "API \($0)" })
                row("Size", d.totalSize > 0 ? d.totalSize.bytes : nil)
                row("APK files", d.apks.isEmpty ? nil : (d.apks.count == 1 ? "1 (single APK)" : "\(d.apks.count) (split)"))
                row("Installed", d.firstInstall)
                row("Updated", d.lastUpdate, last: true)
            } else if loading {
                ProgressView().controlSize(.small).padding(20)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.primary.opacity(0.04), in: .rect(cornerRadius: 16))
    }

    @ViewBuilder
    private func row(_ title: String, _ value: String?, last: Bool = false) -> some View {
        if let value {
            HStack(alignment: .firstTextBaseline) {
                Text(title).foregroundStyle(.secondary)
                Spacer(minLength: 10)
                Text(value)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
            .font(.system(size: 12))
            .padding(.vertical, 7)
            if !last { Divider().opacity(0.5) }
        }
    }
}
