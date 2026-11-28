import SwiftUI
import AppKit

@main
struct HarborApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        Window("Harbor", id: "main") {
            RootView(model: model)
                .frame(minWidth: 1060, minHeight: 680)
                .tint(.mint)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 840)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Install APK…") { model.chooseAndInstall() }
                    .keyboardShortcut("i")
                Button("Upload Files…") { model.selectedSession?.files.chooseAndUpload(); model.section = .files }
                    .keyboardShortcut("u")
                    .disabled(model.selectedSession == nil)
                Button("Take Screenshot") { model.section = .overview; model.selectedSession?.overview.capture() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(model.selectedSession == nil)
                Divider()
                Button("Pair Device over Wi-Fi…") { model.showPairing = true }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Button("Restart adb Server") { model.restartADB() }
            }
            CommandGroup(before: .sidebar) {
                Picker("Appearance", selection: $model.appearance) {
                    ForEach(Appearance.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                Divider()
            }
            CommandMenu("Go") {
                ForEach(Section.allCases) { section in
                    Button(section.title) { model.section = section }
                        .keyboardShortcut(section.shortcut)
                        .disabled(model.selectedSession == nil)
                }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (swift run) rather than an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// APKs opened with Harbor from Finder (or dropped on the Dock icon) get installed.
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in AppModel.shared.install(urls) }
    }
}
