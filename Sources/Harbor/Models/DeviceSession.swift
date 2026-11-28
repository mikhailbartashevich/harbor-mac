import SwiftUI
import AppKit
import DroidKit

/// Per-device state that survives switching between sections and devices.
@MainActor
final class DeviceSession: ObservableObject {
    let client: DeviceClient
    let device: Device
    let overview: OverviewModel
    let files: FilesModel
    let apps: AppsModel
    let shell: ShellModel

    init(app: AppModel, client: DeviceClient, device: Device) {
        self.client = client
        self.device = device
        overview = OverviewModel(app: app, client: client, device: device)
        files = FilesModel(app: app, client: client)
        apps = AppsModel(app: app, client: client)
        shell = ShellModel(app: app, client: client)
    }
}
