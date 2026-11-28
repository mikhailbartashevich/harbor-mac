import Foundation

public struct CommandResult: Sendable {
    public let status: Int32
    public let stdout: Data
    public let stderr: Data

    public init(status: Int32, stdout: Data, stderr: Data) {
        self.status = status
        self.stdout = stdout
        self.stderr = stderr
    }

    public var output: String { String(decoding: stdout, as: UTF8.self) }
    public var errorOutput: String { String(decoding: stderr, as: UTF8.self) }
    public var succeeded: Bool { status == 0 }

    /// The most useful human-readable text: stderr when there is any, otherwise stdout.
    public var message: String {
        let err = errorOutput.trimmed
        return err.isEmpty ? output.trimmed : err
    }
}

public struct ADBError: LocalizedError, Sendable, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Runs a process to completion, collecting stdout and stderr. Cancelling the task terminates it.
public enum ProcessRunner {
    public static func run(_ executable: URL, _ arguments: [String], environment: [String: String]? = nil) async throws -> CommandResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        let box = ProcessBox(process)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<CommandResult, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    do { try process.run() } catch { cont.resume(throwing: error); return }
                    box.started()
                    let errData = DataBox()
                    let group = DispatchGroup()
                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        errData.data = err.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }
                    let outData = out.fileHandleForReading.readDataToEndOfFile()
                    group.wait()
                    process.waitUntilExit()
                    if box.wasCancelled {
                        cont.resume(throwing: CancellationError())
                    } else {
                        cont.resume(returning: CommandResult(status: process.terminationStatus, stdout: outData, stderr: errData.data))
                    }
                }
            }
        } onCancel: {
            box.terminate()
        }
    }
}

final class DataBox: @unchecked Sendable { var data = Data() }

/// Lets cancellation arrive before, during or after launch without racing `Process`.
final class ProcessBox: @unchecked Sendable {
    private let lock = NSLock()
    private let process: Process
    private var isStarted = false
    private var cancelled = false

    init(_ process: Process) { self.process = process }

    var wasCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }

    func started() {
        lock.lock(); isStarted = true; let c = cancelled; lock.unlock()
        if c { process.terminate() }
    }

    func terminate() {
        lock.lock(); cancelled = true; let s = isStarted; lock.unlock()
        if s, process.isRunning { process.terminate() }
    }
}
