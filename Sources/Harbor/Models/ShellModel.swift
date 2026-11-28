import SwiftUI
import DroidKit

struct ShellLine {
    var text: String
    var isError: Bool
}

struct ShellEntry: Identifiable {
    let id = UUID()
    let command: String
    let cwd: String
    let isHost: Bool
    var lines: [ShellLine] = []
    var trimmed = 0
    var exitCode: Int32?
    var isRunning = true
    var rendered = AttributedString()
}

/// An `adb shell` console: each command runs in the remembered working directory and streams its output.
@MainActor
final class ShellModel: ObservableObject {
    static let maxLines = 2500

    struct Quick: Identifiable {
        let title: String
        let symbol: String
        let command: String
        var id: String { command }
    }

    static let quick: [Quick] = [
        Quick(title: "Battery", symbol: "battery.75percent", command: "dumpsys battery"),
        Quick(title: "Top", symbol: "cpu", command: "top -b -n 1 | head -n 30"),
        Quick(title: "Apps", symbol: "shippingbox", command: "pm list packages -3"),
        Quick(title: "Logcat", symbol: "text.alignleft", command: "logcat -d -t 200"),
        Quick(title: "Live log", symbol: "dot.radiowaves.left.and.right", command: "logcat -v time"),
        Quick(title: "Props", symbol: "list.bullet.rectangle", command: "getprop | head -n 80"),
        Quick(title: "Network", symbol: "network", command: "ip -f inet addr"),
        Quick(title: "Storage", symbol: "internaldrive", command: "df -h"),
        Quick(title: "Foreground", symbol: "rectangle.stack", command: "dumpsys activity activities | grep -E 'ResumedActivity'"),
        Quick(title: "Devices", symbol: "cable.connector", command: "adb devices -l"),
    ]

    private unowned let app: AppModel
    let client: DeviceClient

    @Published var input = ""
    @Published private(set) var entries: [ShellEntry] = []
    @Published private(set) var cwd = "/sdcard"
    /// Bumped whenever output grows, so the view can follow the bottom.
    @Published private(set) var revision = 0

    private var history: [String] = UserDefaults.standard.stringArray(forKey: "shellHistory") ?? []
    private var historyIndex: Int?
    private var running: StreamingProcess?
    private var pending: [UUID: [ShellLine]] = [:]
    private var flushScheduled = false

    init(app: AppModel, client: DeviceClient) {
        self.app = app
        self.client = client
    }

    var isRunning: Bool { entries.last?.isRunning == true }

    func submit() {
        let command = input.trimmed
        guard !command.isEmpty else { return }
        input = ""
        historyIndex = nil
        if history.last != command { history.append(command) }
        history = Array(history.suffix(200))
        UserDefaults.standard.set(history, forKey: "shellHistory")
        run(command)
    }

    func run(_ command: String) {
        guard !isRunning else { app.toast("A command is still running — stop it first", .info); return }
        if command == "clear" || command == "cls" { clear(); return }
        if command == "cd" || command.hasPrefix("cd ") {
            changeDirectory(String(command.dropFirst(2)).trimmed)
            return
        }
        let isHost = command.hasPrefix("adb ")
        let entry = ShellEntry(command: command, cwd: cwd, isHost: isHost)
        entries.append(entry)
        if entries.count > 60 { entries.removeFirst(entries.count - 60) }
        revision += 1

        let id = entry.id
        let onLine: @Sendable (String, Bool) -> Void = { [weak self] line, isError in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.receive(id, ShellLine(text: line, isError: isError)) } }
        }
        let onExit: @Sendable (Int32) -> Void = { [weak self] code in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.finish(id, code) } }
        }
        do {
            if isHost {
                var args = Parse.arguments(String(command.dropFirst(4)))
                // Host commands default to this device, unless they name one or are server-wide.
                let global: Set<String> = ["devices", "connect", "disconnect", "pair", "mdns", "version", "kill-server", "start-server", "help"]
                if let first = args.first, !global.contains(first), !args.contains("-s") { args = ["-s", client.serial] + args }
                running = try client.adb.stream(args, onLine: onLine, onExit: onExit)
            } else {
                running = try client.streamShell("cd \(cwd.shellQuoted) 2>/dev/null; \(command)", onLine: onLine, onExit: onExit)
            }
        } catch {
            receive(id, ShellLine(text: error.localizedDescription, isError: true))
            finish(id, -1)
        }
    }

    func stop() { running?.cancel() }

    func clear() {
        withAnimation(.smooth(duration: 0.2)) { entries.removeAll() }
    }

    func historyUp() {
        guard !history.isEmpty else { return }
        let i = max(0, (historyIndex ?? history.count) - 1)
        historyIndex = i
        input = history[i]
    }

    func historyDown() {
        guard let i = historyIndex else { return }
        if i + 1 < history.count {
            historyIndex = i + 1
            input = history[i + 1]
        } else {
            historyIndex = nil
            input = ""
        }
    }

    private func changeDirectory(_ target: String) {
        let destination = target.isEmpty ? "/sdcard" : target
        let from = cwd
        Task {
            let r = try? await client.shell("cd \(from.shellQuoted) && cd \(destination.shellQuoted) && pwd")
            var entry = ShellEntry(command: "cd \(target)", cwd: from, isHost: false)
            entry.isRunning = false
            if let r, r.succeeded, let dir = r.output.split(whereSeparator: \.isNewline).last {
                cwd = String(dir)
                entry.exitCode = 0
            } else {
                entry.lines = [ShellLine(text: "cd: \(destination): No such directory", isError: true)]
                entry.exitCode = 1
                entry.rendered = Self.render(entry.lines)
            }
            entries.append(entry)
            revision += 1
        }
    }

    private func receive(_ id: UUID, _ line: ShellLine) {
        pending[id, default: []].append(line)
        guard !flushScheduled else { return }
        flushScheduled = true
        Task {
            try? await Task.sleep(for: .milliseconds(70))
            flush()
        }
    }

    private func flush() {
        flushScheduled = false
        for (id, lines) in pending {
            guard let i = entries.firstIndex(where: { $0.id == id }) else { continue }
            entries[i].lines += lines
            let overflow = entries[i].lines.count - Self.maxLines
            if overflow > 0 {
                entries[i].lines.removeFirst(overflow)
                entries[i].trimmed += overflow
            }
            entries[i].rendered = Self.render(entries[i].lines)
        }
        pending.removeAll()
        revision += 1
    }

    private func finish(_ id: UUID, _ code: Int32) {
        flush()
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].isRunning = false
        entries[i].exitCode = code
        running = nil
        revision += 1
    }

    private static func render(_ lines: [ShellLine]) -> AttributedString {
        var out = AttributedString()
        var buffer = ""
        var bufferIsError = false
        func emit() {
            guard !buffer.isEmpty else { return }
            var chunk = AttributedString(buffer)
            if bufferIsError { chunk.foregroundColor = .red.opacity(0.9) }
            out += chunk
            buffer = ""
        }
        for (n, line) in lines.enumerated() {
            if line.isError != bufferIsError { emit(); bufferIsError = line.isError }
            buffer += line.text
            if n < lines.count - 1 { buffer += "\n" }
        }
        emit()
        return out
    }
}
