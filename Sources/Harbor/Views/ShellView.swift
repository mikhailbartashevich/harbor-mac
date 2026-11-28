import SwiftUI
import DroidKit

struct ShellView: View {
    @ObservedObject var model: ShellModel
    var deviceName: String
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 16) {
            PageHeader(title: "Shell", subtitle: "adb -s \(model.client.serial) shell — or type “adb …” to run any adb command") {
                HStack(spacing: 8) {
                    GlassIconButton(symbol: "trash", help: "Clear the console", disabled: model.entries.isEmpty) { model.clear() }
                }
            }

            VStack(spacing: 0) {
                output
                Divider().opacity(0.4)
                quickBar
                inputRow
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassEffect(.regular.tint(.black.opacity(0.28)), in: .rect(cornerRadius: 24))
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 18)
        .onAppear { focused = true }
    }

    private var output: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if model.entries.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Connected to \(deviceName).")
                            Text("Commands run in the current folder on the device; “cd” works as you'd expect.")
                            Text("↑ / ↓ browse history · “clear” empties the console · ⌘. stops a running command")
                        }
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                    }
                    ForEach(model.entries) { entry in
                        EntryView(entry: entry)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: model.revision) { _, _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    private var quickBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(ShellModel.quick) { q in
                    Button {
                        model.run(q.command)
                    } label: {
                        Label(q.title, systemImage: q.symbol)
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .glassButton()
                    .controlSize(.small)
                    .help(q.command)
                    .disabled(model.isRunning)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.never)
    }

    private var inputRow: some View {
        HStack(spacing: 8) {
            Text(prompt)
                .foregroundStyle(.mint)
                .lineLimit(1)
                .truncationMode(.head)
                .frame(maxWidth: 260, alignment: .leading)
                .fixedSize()
            TextField("command", text: $model.input)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit { model.submit(); focused = true }
                .onKeyPress(.upArrow) { model.historyUp(); return .handled }
                .onKeyPress(.downArrow) { model.historyDown(); return .handled }
                .disabled(model.isRunning)
            if model.isRunning {
                Button {
                    model.stop()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(.glass)
                .tint(.red)
                .keyboardShortcut(".", modifiers: .command)
                .transition(.scale.combined(with: .opacity))
            } else {
                Button {
                    model.submit()
                    focused = true
                } label: {
                    Image(systemName: "return")
                }
                .glassButton()
                .disabled(model.input.trimmed.isEmpty)
                .help("Run (Return)")
            }
        }
        .font(.system(size: 13, design: .monospaced))
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .animation(.smooth(duration: 0.2), value: model.isRunning)
    }

    private var prompt: String {
        let short = deviceName.split(separator: " ").first.map(String.init) ?? "device"
        return "\(short.lowercased()):\(model.cwd) $"
    }
}

private struct EntryView: View {
    var entry: ShellEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: entry.isHost ? "desktopcomputer" : "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(entry.isHost ? .blue : .mint)
                Text(entry.command)
                    .fontWeight(.semibold)
                    .textSelection(.enabled)
                Text(entry.cwd)
                    .foregroundStyle(.tertiary)
                    .font(.system(size: 11, design: .monospaced))
                Spacer()
                if entry.isRunning {
                    ProgressView().controlSize(.mini)
                } else if let code = entry.exitCode, code != 0 {
                    Text("exit \(code)")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.red.opacity(0.15), in: .capsule)
                }
            }
            if entry.trimmed > 0 {
                Text("… \(entry.trimmed) earlier lines not shown")
                    .foregroundStyle(.tertiary)
            }
            if !entry.lines.isEmpty {
                Text(entry.rendered)
                    .foregroundStyle(.primary.opacity(0.88))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.system(size: 12, design: .monospaced))
    }
}
