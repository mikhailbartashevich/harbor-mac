import SwiftUI
import AppKit
import DroidKit

struct RootView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .toolbar(removing: .sidebarToggle)
                .frame(minWidth: 230)
                .navigationSplitViewColumnWidth(min: 230, ideal: 250, max: 300)
        } detail: {
            ZStack {
                AuroraBackground()
                    .backgroundExtensionEffect()
                DetailContent(model: model)
            }
            .overlay(alignment: .bottom) {
                ToastStack(model: model)
                    .padding(.bottom, 22)
                    .padding(.horizontal, 120)
            }
            .overlay(alignment: .bottomTrailing) {
                TransfersDock(center: model.transfers)
                    .padding(20)
            }
        }
        .sheet(isPresented: $model.showPairing) {
            PairingSheet(app: model)
        }
        .onAppear { model.start() }
    }
}

struct DetailContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Group {
            if model.adb == nil {
                ADBMissingView(model: model)
            } else if !model.didLoadDevices {
                ProgressView().controlSize(.large)
            } else if let device = model.selectedDevice {
                if let session = model.session(for: device) {
                    SessionView(model: model, session: session)
                        .id(device.serial)
                        .transition(.opacity)
                } else {
                    DeviceStateView(model: model, device: device)
                }
            } else {
                NoDeviceView(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SessionView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var session: DeviceSession

    var body: some View {
        ZStack {
            switch model.section {
            case .overview: OverviewView(model: session.overview, app: model)
            case .files: FilesView(model: session.files, apps: session.apps)
            case .apps: AppsView(model: session.apps)
            case .shell: ShellView(model: session.shell, deviceName: model.name(for: session.device))
            }
        }
        .transition(.opacity)
        .animation(.smooth(duration: 0.25), value: model.section)
    }
}

// MARK: - Sidebar
