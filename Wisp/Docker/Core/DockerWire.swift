import Foundation

/// HTTP/1.1 as the Docker engine speaks it on its Unix socket: one request per connection
/// (`Connection: close`), bodies often chunked. Pure functions, so the tests can feed it bytes.
enum HTTPWire {
    struct Failure: Error, Equatable {
        let reason: String
    }

    static func request(method: String, path: String, body: Data? = nil) -> Data {
        var head = "\(method) \(path) HTTP/1.1\r\nHost: docker\r\nUser-Agent: wisp\r\nConnection: close\r\n"
        if let body {
            head += "Content-Type: application/json\r\nContent-Length: \(body.count)\r\n"
        } else if method != "GET" {
            head += "Content-Length: 0\r\n"
        }
        head += "\r\n"
        var data = Data(head.utf8)
        if let body { data.append(body) }
        return data
    }

    /// Where the headers end, and what they say.
    struct Head: Equatable {
        let status: Int
        /// Names in lower case.
        let headers: [String: String]
        /// The first byte of the body.
        let bodyStart: Int

        var isChunked: Bool { headers["transfer-encoding"]?.lowercased().contains("chunked") == true }
    }

    /// `nil` while the headers haven't all arrived.
    static func head(of data: Data) throws -> Head? {
        guard let end = data.firstRange(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let text = String(data: data[data.startIndex..<end.lowerBound], encoding: .utf8) else {
            throw Failure(reason: "headers aren't text")
        }
        var lines = text.components(separatedBy: "\r\n")
        let statusLine = lines.removeFirst().split(separator: " ")
        guard statusLine.count >= 2, statusLine[0].hasPrefix("HTTP/"), let status = Int(statusLine[1]) else {
            throw Failure(reason: "no status line")
        }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            headers[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return Head(status: status, headers: headers, bodyStart: end.upperBound - data.startIndex)
    }

    /// A whole response, read until the engine closed the connection.
    static func parse(_ data: Data) throws -> HTTPResponse {
        guard let head = try head(of: data) else { throw Failure(reason: "incomplete headers") }
        let raw = data.subdata(in: (data.startIndex + head.bodyStart)..<data.endIndex)
        var body = raw
        if head.isChunked {
            var decoder = ChunkedDecoder()
            body = decoder.feed(raw)
        } else if let length = head.headers["content-length"].flatMap(Int.init), length < raw.count {
            body = raw.prefix(length)
        }
        return HTTPResponse(status: head.status, headers: head.headers, body: body)
    }
}

/// Undoes `Transfer-Encoding: chunked` bit by bit, as the bytes arrive (the event stream
/// never ends, so it can't wait for the whole body).
struct ChunkedDecoder {
    private var buffer = Data()
    /// Bytes still to come of the chunk being read; nil between chunks.
    private var remaining: Int?
    private(set) var finished = false

    mutating func feed(_ data: Data) -> Data {
        buffer.append(data)
        var output = Data()
        while !finished {
            if let left = remaining {
                if left == 0 {
                    // The CRLF after a chunk.
                    guard buffer.count >= 2 else { break }
                    buffer.removeFirst(2)
                    remaining = nil
                    continue
                }
                guard !buffer.isEmpty else { break }
                let take = min(left, buffer.count)
                output.append(buffer.prefix(take))
                buffer.removeFirst(take)
                remaining = left - take
            } else {
                guard let lineEnd = buffer.firstRange(of: Data("\r\n".utf8)) else { break }
                let sizeText =
                    String(decoding: buffer[buffer.startIndex..<lineEnd.lowerBound], as: UTF8.self)
                    .split(separator: ";").first.map(String.init) ?? ""
                buffer.removeSubrange(buffer.startIndex..<lineEnd.upperBound)
                guard let size = Int(sizeText.trimmingCharacters(in: .whitespaces), radix: 16) else {
                    finished = true
                    break
                }
                if size == 0 {
                    finished = true
                } else {
                    remaining = size
                }
            }
        }
        return output
    }
}

/// Splits a stream of bytes into lines (the event stream sends one JSON object per line).
struct LineSplitter {
    private var buffer = Data()

    mutating func feed(_ data: Data) -> [Data] {
        buffer.append(data)
        var lines: [Data] = []
        while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = buffer[buffer.startIndex..<newline]
            if !line.isEmpty { lines.append(Data(line)) }
            buffer.removeSubrange(buffer.startIndex...newline)
        }
        return lines
    }
}

/// One line of a container's output.
struct DockerLogLine: Equatable, Sendable {
    enum Stream: Equatable, Sendable { case stdout, stderr }

    var stream: Stream
    var time: Date?
    var text: String
}

enum DockerLogs {
    /// A container without a TTY sends its logs in frames: one byte for the stream, three
    /// zeros, the length as four big-endian bytes, then the text. With a TTY it is plain text.
    static func lines(from data: Data) -> [DockerLogLine] {
        let bytes = [UInt8](data)
        var result: [DockerLogLine] = []
        guard isMultiplexed(bytes) else {
            return split(String(decoding: bytes, as: UTF8.self), stream: .stdout)
        }
        var index = 0
        while index + 8 <= bytes.count {
            let stream: DockerLogLine.Stream = bytes[index] == 2 ? .stderr : .stdout
            let size =
                Int(bytes[index + 4]) << 24 | Int(bytes[index + 5]) << 16 | Int(bytes[index + 6]) << 8
                | Int(bytes[index + 7])
            let start = index + 8
            let end = min(start + size, bytes.count)
            result += split(String(decoding: bytes[start..<end], as: UTF8.self), stream: stream)
            index = end
        }
        return result
    }

    private static func isMultiplexed(_ bytes: [UInt8]) -> Bool {
        bytes.count >= 8 && bytes[0] <= 2 && bytes[1] == 0 && bytes[2] == 0 && bytes[3] == 0
    }

    /// Lines asked for with `timestamps=1` start with an RFC 3339 time and a space.
    private static func split(_ text: String, stream: DockerLogLine.Stream) -> [DockerLogLine] {
        text.split(whereSeparator: \.isNewline).map { line in
            let line = String(line)
            if let space = line.firstIndex(of: " "), let time = parseTime(String(line[..<space])) {
                return DockerLogLine(stream: stream, time: time, text: String(line[line.index(after: space)...]))
            }
            return DockerLogLine(stream: stream, time: nil, text: line)
        }
    }

    /// Docker writes nanoseconds, which `ISO8601DateFormatter` doesn't read; cut to milliseconds.
    static func parseTime(_ text: String) -> Date? {
        guard text.count >= 20, text.hasSuffix("Z") || text.contains("+") else { return nil }
        var trimmed = text
        if let dot = text.firstIndex(of: ".") {
            let zone = text[text.index(before: text.endIndex)] == "Z" ? "Z" : ""
            let fraction = text[text.index(after: dot)...].prefix { $0.isNumber }
            trimmed = String(text[..<dot]) + "." + String(fraction.prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0) + zone
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: trimmed) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    /// The line that best says why a container stopped: the last one that sounds like an
    /// error, or else the last line.
    static func reason(in lines: [DockerLogLine]) -> String? {
        let meaningful = lines.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        let error = meaningful.last { tone(of: $0.text) == .error && !$0.text.trimmingCharacters(in: .whitespaces).hasPrefix("at ") }
        return (error ?? meaningful.last)?.text.trimmingCharacters(in: .whitespaces)
    }

    enum Tone: Equatable { case normal, warning, error }

    /// How a log line is coloured (board *container-detail*).
    static func tone(of text: String) -> Tone {
        let lower = text.lowercased()
        let trimmed = lower.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("at ")
            || ["error", "exception", "fatal", "panic", "exited with code", "traceback"].contains(where: lower.contains)
        {
            return .error
        }
        if ["warn", "retry", "deprecated"].contains(where: lower.contains) { return .warning }
        return .normal
    }
}
