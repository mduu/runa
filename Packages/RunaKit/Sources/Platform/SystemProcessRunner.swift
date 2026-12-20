import Foundation

/// Runs child processes with `Foundation.Process` (adapted from Sylvra).
public struct SystemProcessRunner: ProcessRunning {
    public init() {}

    public func run(
        _ executable: URL, arguments: [String], workingDirectory: URL?, environment: [String: String]
    ) async throws -> ProcessResult {
        let box = ProcessBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments
                process.currentDirectoryURL = workingDirectory
                process.environment = ExecutableLocator.environment.merging(environment) { $1 }
                process.standardInput = FileHandle.nullDevice
                let stdout = Pipe()
                let stderr = Pipe()
                process.standardOutput = stdout
                process.standardError = stderr
                // Read both pipes at once, so a large output cannot block the child.
                let output = PipeBuffer(pipe: stdout)
                let errors = PipeBuffer(pipe: stderr)
                process.terminationHandler = { finished in
                    continuation.resume(
                        returning: ProcessResult(
                            exitCode: finished.terminationStatus, standardOutput: output.finish(),
                            standardError: errors.finish()))
                }
                do {
                    guard !box.isCancelled else { throw CancellationError() }
                    try process.run()
                    // `terminate()` on a process that never ran raises an exception, so the box gets it now.
                    box.set(process)
                } catch {
                    // Without a child, only closing the write ends lets the readers finish.
                    try? stdout.fileHandleForWriting.close()
                    try? stderr.fileHandleForWriting.close()
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            box.terminate()
        }
    }
}

/// Reads a pipe to its end on a thread of its own.
private final class PipeBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private let done = DispatchGroup()

    init(pipe: Pipe) {
        let handle = pipe.fileHandleForReading
        done.enter()
        let reader = Thread { [self] in
            let all = handle.readDataToEndOfFile()
            lock.withLock { data = all }
            done.leave()
        }
        reader.qualityOfService = .userInitiated
        reader.start()
    }

    func finish() -> String {
        done.wait()
        return lock.withLock { String(decoding: data, as: UTF8.self) }
    }
}

/// Holds the running process so that a task cancellation can stop it.
private final class ProcessBox: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    var isCancelled: Bool { lock.withLock { cancelled } }

    func set(_ process: Process) {
        let cancelled = lock.withLock {
            self.process = process
            return self.cancelled
        }
        if cancelled, process.isRunning { process.terminate() }
    }

    func terminate() {
        let process = lock.withLock {
            cancelled = true
            return self.process
        }
        if let process, process.isRunning { process.terminate() }
    }
}
