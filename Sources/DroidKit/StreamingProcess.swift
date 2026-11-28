import Foundation

/// A long-running process whose output is delivered line by line (`isError` marks stderr).
public final class StreamingProcess: @unchecked Sendable {
    private let process = Process()
    private let queue = DispatchQueue(label: "harbor.stream")
    private var buffers = [Data(), Data()]

    public init(executable: URL, arguments: [String],
                onLine: @escaping @Sendable (_ line: String, _ isError: Bool) -> Void,
                onExit: @escaping @Sendable (Int32) -> Void) throws {
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        let pipes = [Pipe(), Pipe()]
        process.standardOutput = pipes[0]
        process.standardError = pipes[1]
        let group = DispatchGroup()
        for (index, pipe) in pipes.enumerated() {
            group.enter()
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                if chunk.isEmpty {
                    handle.readabilityHandler = nil
                    self.queue.async { self.flush(index, final: true, onLine); group.leave() }
                } else {
                    self.queue.async { self.buffers[index].append(chunk); self.flush(index, final: false, onLine) }
                }
            }
        }
        process.terminationHandler = { p in
            group.notify(queue: self.queue) { onExit(p.terminationStatus) }
        }
        try process.run()
    }

    public var isRunning: Bool { process.isRunning }

    /// Sends Ctrl-C, then terminates if the process is still alive shortly after.
    public func cancel() {
        guard process.isRunning else { return }
        process.interrupt()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.6) { [process] in
            if process.isRunning { process.terminate() }
        }
    }

    private func flush(_ index: Int, final: Bool, _ onLine: (String, Bool) -> Void) {
        let buf = buffers[index]
        var start = buf.startIndex
        while let nl = buf[start...].firstIndex(of: 0x0A) {
            onLine(Self.decode(buf[start..<nl]), index == 1)
            start = buf.index(after: nl)
        }
        var rest = Data(buf[start...])
        if final, !rest.isEmpty {
            onLine(Self.decode(rest[...]), index == 1)
            rest.removeAll()
        }
        buffers[index] = rest
    }

    private static func decode(_ data: Data.SubSequence) -> String {
        var s = String(decoding: data, as: UTF8.self)
        if s.hasSuffix("\r") { s.removeLast() }
        return s
    }
}
