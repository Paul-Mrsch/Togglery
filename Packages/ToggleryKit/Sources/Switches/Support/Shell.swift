import Foundation
import ToggleryCore

enum Shell {
    struct Failure: Error { let status: Int32; let message: String }

    /// Runs a system tool off the main thread. Arguments are passed as is, never through a shell.
    @discardableResult
    static func run(_ path: String, _ arguments: [String], timeout: TimeInterval = 30) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(filePath: path)
                process.arguments = arguments
                let output = Pipe(), errors = Pipe()
                process.standardOutput = output
                process.standardError = errors
                do { try process.run() } catch { return continuation.resume(throwing: error) }
                let timer = DispatchWorkItem { process.terminate() }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
                // The tools used here print a few lines at most, far below a pipe's capacity.
                let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                process.waitUntilExit()
                timer.cancel()
                if process.terminationStatus == 0 {
                    continuation.resume(returning: text.trimmingCharacters(in: .whitespacesAndNewlines))
                } else {
                    continuation.resume(throwing: Failure(status: process.terminationStatus, message: message))
                }
            }
        }
    }
}
