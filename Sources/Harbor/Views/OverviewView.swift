import SwiftUI
import AppKit
import DroidKit

final class OverviewUI: ObservableObject {
    @Published var askURL = false
    @Published var url = ""
    @Published var askText = false
    @Published var text = ""
    @Published var confirmReboot: RebootMode?
}

struct OverviewView: View {
    @ObservedObject var model: OverviewModel
    @ObservedObject var app: AppModel
    @StateObject private var ui = OverviewUI()

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HeroCard(model: model, app: app)
                    .entrance(0)
                if let info = model.info {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                        BatteryTile(battery: info.battery).entrance(1)
                        CapacityTile(title: "Storage", symbol: "internaldrive.fill", tint: .blue, capacity: info.storage,
                                     caption: { "\($0.free.bytes) free" }).entrance(2)
                        CapacityTile(title: "Memory", symbol: "memorychip.fill", tint: .purple, capacity: info.memory,
                                     caption: { "\($0.free.bytes) available" }).entrance(3)
                        DisplayTile(info: info).entrance(4)
                        NetworkTile(model: model, device: model.device, info: info).entrance(5)
                        SystemTile(info: info).entrance(6)
                    }
                } else if let error = model.error {
                    EmptyState(symbol: "exclamationmark.triangle", title: "Couldn't read device info", message: error, tint: .orange) {
                        Button("Try Again") { model.reload() }.glassButton()
                    }
                    .frame(height: 260)
                } else {
                    ProgressView().controlSize(.large).frame(height: 260)
                }

                HStack(alignment: .top, spacing: 16) {
                    ScreenshotCard(model: model)
                        .frame(width: 360)
                    ActionsCard(model: model, ui: ui)
                }
                .entrance(7)
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)
            .padding(.bottom, 90)
        }
        .scrollIndicators(.automatic)
        .onAppear { model.loadIfNeeded() }
        .alert("Open a link on the device", isPresented: $ui.askURL) {
            TextField("https://example.com", text: $ui.url)
            Button("Open") { model.openURL(ui.url) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Opens in the phone's default browser or the app that handles it.")
        }
        .alert("Type on the device", isPresented: $ui.askText) {
            TextField("Text", text: $ui.text)
            Button("Send") { model.typeText(ui.text); ui.text = "" }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Types into the focused text field on the phone. Plain ASCII characters only.")
        }
        .confirmationDialog(ui.confirmReboot.map { $0 == .system ? "Restart the device?" : "Reboot into \($0.title.lowercased())?" } ?? "",
                            isPresented: Binding(get: { ui.confirmReboot != nil }, set: { if !$0 { ui.confirmReboot = nil } })) {
            if let mode = ui.confirmReboot {
                Button(mode.title, role: .destructive) { model.reboot(mode) }
            }
        } message: {
            Text("The connection drops until the device is back.")
        }
    }
}
