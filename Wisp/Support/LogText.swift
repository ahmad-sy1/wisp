import Foundation

/// Lines of a log, read by a person: which colour they get and which one says what went wrong.
/// Shared by Docker's container logs and Vercel's build logs.
enum LogText {
    /// The line that best says why something stopped: the last one that sounds like an error
    /// (not a stack frame), or else the last line.
    static func reason(in lines: [String]) -> String? {
        let meaningful = lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let error = meaningful.last { tone(of: $0) == .error && !$0.hasPrefix("at ") }
        return error ?? meaningful.last
    }

    enum Tone: Equatable { case normal, warning, error }

    /// How a log line is coloured (boards 16.1, 17.1).
    static func tone(of text: String) -> Tone {
        let lower = text.lowercased()
        let trimmed = lower.trimmingCharacters(in: .whitespaces)
        let errors = ["error", "exception", "fatal", "panic", "exited with code", "traceback", "failed"]
        if trimmed.hasPrefix("at ") || errors.contains(where: lower.contains) { return .error }
        if ["warn", "retry", "deprecated"].contains(where: lower.contains) { return .warning }
        return .normal
    }
}
