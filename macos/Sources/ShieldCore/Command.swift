import Foundation

/// A program and its arguments. No shell reads them.
public struct Line: Equatable, Sendable {
    public let program: String, args: [String]
    public init(_ program: String, _ args: [String]) { self.program = program; self.args = args }
}
/// How a program ended (127 when it could not be started), and all it said.
public struct Answer: Equatable, Sendable {
    public let code: Int32, out: String
    public init(code: Int32, out: String) { self.code = code; self.out = out }
}

/// Ends a running program. Stopped before the program starts, it never starts.
public final class Stopper: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?, stopped = false
    public init() {}
    public var isStopped: Bool { lock.withLock { stopped } }
    public func stop() { lock.withLock { stopped = true; if let process, process.isRunning { process.terminate() } } }
    fileprivate func start(_ p: Process) throws -> Bool { try lock.withLock { if stopped { return false }; try p.run(); process = p; return true } }
    fileprivate func ended() { lock.withLock { process = nil } }
}

public enum Command {
    /// `seconds`: how long it may take. Never throws: a program that cannot run is an answer too.
    public static func run(_ line: Line, seconds: Double? = nil, stopper: Stopper = Stopper()) async -> Answer {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .utility).async {
                let process = Process(), pipe = Pipe(), ended = DispatchSemaphore(value: 0)
                process.executableURL = URL(filePath: line.program); process.arguments = line.args
                process.standardInput = FileHandle.nullDevice; process.standardOutput = pipe; process.standardError = pipe
                process.terminationHandler = { _ in ended.signal() }
                do { guard try stopper.start(process) else { return done.resume(returning: Answer(code: 143, out: "")) } }
                catch { return done.resume(returning: Answer(code: 127, out: "\(error.localizedDescription)\n")) }
                var limit: DispatchWorkItem?
                if let seconds {
                    limit = DispatchWorkItem { stopper.stop() }
                    DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: limit!)
                }
                let out = pipe.fileHandleForReading.readDataToEndOfFile()
                ended.wait(); limit?.cancel(); stopper.ended()
                let code = process.terminationReason == .exit ? process.terminationStatus : 128 + process.terminationStatus
                done.resume(returning: Answer(code: code, out: String(decoding: out, as: UTF8.self)))
            }
        }
    }
}

/// Something the app will not do, in words for the person using it.
public struct Refusal: Error, LocalizedError, Equatable {
    public let errorDescription: String?
    public init(_ text: String) { errorDescription = text }
}
