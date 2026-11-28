import SwiftUI
import DroidKit

struct PairingSheet: View {
    @ObservedObject var app: AppModel
    @StateObject private var model: PairingModel
    @Environment(\.dismiss) private var dismiss

    init(app: AppModel) {
        self.app = app
        _model = StateObject(wrappedValue: PairingModel(app: app))
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect over Wi-Fi")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("Your Mac and phone need to be on the same network.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).frame(width: 16, height: 16)
                }
                .glassButton()
                .buttonBorderShape(.circle)
                .keyboardShortcut(.cancelAction)
            }

            Picker("Method", selection: $model.mode) {
                ForEach(PairingModel.Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Group {
                switch model.mode {
                case .qr: qrPane
                case .code: codePane
                case .connect: connectPane
                }
            }
            .frame(maxWidth: .infinity, minHeight: 330, alignment: .top)
            .transition(.opacity)

            StatusLine(status: model.status)
                .frame(height: 30)
        }
        .padding(26)
        .frame(width: 560)
        .animation(.smooth(duration: 0.25), value: model.mode)
        .animation(.smooth(duration: 0.25), value: model.status)
        .onAppear { model.appear() }
        .onDisappear { model.disappear() }
        .onChange(of: model.status) { _, status in
            if case .success = status {
                Task { try? await Task.sleep(for: .seconds(1.3)); dismiss() }
            }
        }
    }

    private var qrPane: some View {
        HStack(alignment: .center, spacing: 26) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.white)
                if let image = model.qrImage {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(16)
                }
            }
            .frame(width: 220, height: 220)
            .shadow(color: .black.opacity(0.2), radius: 14, y: 6)
            .id(model.qr.serviceName)
            .transition(.scale(scale: 0.9).combined(with: .opacity))

            VStack(alignment: .leading, spacing: 14) {
                Instruction(n: 1, text: "On the phone open **Settings → Developer options → Wireless debugging** and turn it on.")
                Instruction(n: 2, text: "Tap **Pair device with QR code**.")
                Instruction(n: 3, text: "Scan this code. Harbor connects as soon as the phone answers.")
                Button("New Code", systemImage: "arrow.triangle.2.circlepath") { model.regenerate() }
                    .glassButton()
                    .controlSize(.small)
            }
        }
        .padding(.top, 10)
    }

    private var codePane: some View {
        VStack(alignment: .leading, spacing: 16) {
            Instruction(n: 1, text: "In **Wireless debugging**, tap **Pair device with pairing code**.")
            Instruction(n: 2, text: "Enter the IP address & port and the six-digit code it shows.")
            VStack(spacing: 10) {
                LabeledField(title: "IP address & port", prompt: "192.168.1.20:37099", text: $model.pairAddress)
                LabeledField(title: "Pairing code", prompt: "123456", text: $model.pairCode, monospaced: true)
            }
            .padding(.top, 4)
            HStack {
                Spacer()
                Button {
                    model.pairWithCode()
                } label: {
                    Label("Pair", systemImage: "link").padding(.horizontal, 10)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(model.isBusy)
            }
        }
    }

    private var connectPane: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Already paired, or the phone listens on TCP (after **adb tcpip 5555**)? Connect straight to its address. The IP and port are shown under **Wireless debugging**.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            LabeledField(title: "IP address", prompt: "192.168.1.20:5555", text: $model.connectAddress)
            HStack {
                if let usb = app.devices.first(where: { $0.isReady && !$0.isWireless }), let session = app.session(for: usb) {
                    Button {
                        session.overview.loadIfNeeded()
                        session.overview.enableWireless()
                        dismiss()
                    } label: {
                        Label("Switch \(app.name(for: usb)) to Wi-Fi", systemImage: "cable.connector.slash")
                    }
                    .glassButton()
                    .help("Runs adb tcpip 5555 on the USB device and connects to it over Wi-Fi")
                }
                Spacer()
                Button {
                    model.connect()
                } label: {
                    Label("Connect", systemImage: "wifi").padding(.horizontal, 10)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(model.isBusy || model.connectAddress.trimmed.isEmpty)
            }
        }
    }
}

private struct Instruction: View {
    var n: Int
    var text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor.gradient, in: .circle)
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct LabeledField: View {
    var title: String
    var prompt: String
    @Binding var text: String
    var monospaced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 15, design: monospaced ? .monospaced : .default))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .rect(cornerRadius: 12))
        }
    }
}

private struct StatusLine: View {
    var status: PairingModel.Status

    var body: some View {
        HStack(spacing: 8) {
            switch status {
            case .idle:
                EmptyView()
            case .waiting:
                ProgressView().controlSize(.small)
                Text("Waiting for your phone to scan the code…").foregroundStyle(.secondary)
            case .working(let text):
                ProgressView().controlSize(.small)
                Text(text)
            case .success(let text):
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    .symbolEffect(.bounce, options: .nonRepeating)
                Text(text).fontWeight(.semibold)
            case .failure(let text):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(text).lineLimit(2)
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity)
    }
}
