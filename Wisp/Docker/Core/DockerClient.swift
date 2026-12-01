import Darwin
import Foundation

enum DockerError: Error, Equatable {
    /// No engine listens on the socket.
    case notRunning
    case status(Int, String)
    case badAnswer
}

/// What wisp asks the engine. A protocol, so the store can run on demo data.
protocol DockerEngine: Sendable {
    func containers() async throws -> [DockerContainer]
    func logs(_ id: String, tail: Int) async throws -> [DockerLogLine]
    func times(_ id: String) async throws -> (started: Date?, finished: Date?)
    func usage(_ id: String) async throws -> (cpu: Double?, memory: Double?)
    func start(_ id: String) async throws
    func stop(_ id: String) async throws
    func restart(_ id: String) async throws
    /// Calls `onEvent` for each container event until the engine goes away or `cancel` runs.
    func events(onEvent: @escaping @Sendable (DockerEvent) -> Void, onEnd: @escaping @Sendable () -> Void) -> DockerStream
}

/// A long-lived request; cancelling closes its socket.
final class DockerStream: @unchecked Sendable {
    private let lock = NSLock()
    private var fd: Int32 = -1
    private var cancelled = false

    init() {}

    fileprivate func attach(_ fd: Int32) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled else { return false }
        self.fd = fd
        return true
    }

    /// The socket is about to close: a late `cancel` must not reach a reused descriptor.
    fileprivate func detach() {
        lock.lock()
        defer { lock.unlock() }
        fd = -1
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        cancelled = true
        if fd >= 0 { Darwin.shutdown(fd, SHUT_RDWR) }
    }
}

/// The engine's API on its Unix socket. Each request opens its own connection on a
/// background thread; the event stream keeps one thread blocked in `read`, which costs nothing.
struct DockerClient: DockerEngine {
    let socketPath: String
    /// The oldest API version that has everything used here (Docker 20.10).
    private static let version = "/v1.41"

    func containers() async throws -> [DockerContainer] {
        try DockerParser.containers(try await get("/containers/json?all=1"))
    }

    func logs(_ id: String, tail: Int) async throws -> [DockerLogLine] {
        DockerLogs.lines(from: try await get("/containers/\(id)/logs?stdout=1&stderr=1&timestamps=1&tail=\(tail)"))
    }

    func times(_ id: String) async throws -> (started: Date?, finished: Date?) {
        DockerParser.times(try await get("/containers/\(id)/json"))
    }

    func usage(_ id: String) async throws -> (cpu: Double?, memory: Double?) {
        DockerParser.usage(try await get("/containers/\(id)/stats?stream=false"))
    }

    func start(_ id: String) async throws { try await post("/containers/\(id)/start") }
    func stop(_ id: String) async throws { try await post("/containers/\(id)/stop?t=10") }
    func restart(_ id: String) async throws { try await post("/containers/\(id)/restart?t=10") }

    private func get(_ path: String) async throws -> Data {
        let response = try await send("GET", path)
        guard (200..<300).contains(response.status) else {
            throw DockerError.status(response.status, String(decoding: response.body.prefix(200), as: UTF8.self))
        }
        return response.body
    }

    private func post(_ path: String) async throws {
        let response = try await send("POST", path)
        // 304: already started or stopped.
        guard (200..<300).contains(response.status) || response.status == 304 else {
            throw DockerError.status(response.status, String(decoding: response.body.prefix(200), as: UTF8.self))
        }
    }

    private func send(_ method: String, _ path: String) async throws -> HTTPResponse {
        let socketPath = socketPath
        let request = HTTPWire.request(method: method, path: Self.version + path)
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let fd = try UnixSocket.connect(socketPath, timeout: 15)
                    defer { close(fd) }
                    try UnixSocket.write(request, to: fd)
                    var data = Data()
                    while let chunk = try UnixSocket.read(fd) { data.append(chunk) }
                    continuation.resume(returning: try HTTPWire.parse(data))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func events(onEvent: @escaping @Sendable (DockerEvent) -> Void, onEnd: @escaping @Sendable () -> Void) -> DockerStream {
        let stream = DockerStream()
        let socketPath = socketPath
        // Health checks run `exec` every few seconds; those events aren't wanted.
        let wanted = #"["create","start","restart","kill","stop","die","oom","destroy","health_status"]"#
        let filters = #"{"type":["container"],"event":\#(wanted)}"#.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let request = HTTPWire.request(method: "GET", path: Self.version + "/events?filters=\(filters)")
        let thread = Thread {
            defer { onEnd() }
            guard let fd = try? UnixSocket.connect(socketPath, timeout: 0) else { return }
            defer {
                stream.detach()
                close(fd)
            }
            guard stream.attach(fd), (try? UnixSocket.write(request, to: fd)) != nil else { return }
            var headerBuffer = Data()
            var head: HTTPWire.Head?
            var chunks = ChunkedDecoder()
            var lines = LineSplitter()
            while let data = try? UnixSocket.read(fd) {
                var body = data
                if head == nil {
                    headerBuffer.append(data)
                    guard let found = try? HTTPWire.head(of: headerBuffer) else { continue }
                    guard found.status == 200 else { return }
                    head = found
                    body = headerBuffer.subdata(in: (headerBuffer.startIndex + found.bodyStart)..<headerBuffer.endIndex)
                }
                let decoded = head?.isChunked == true ? chunks.feed(body) : body
                for line in lines.feed(decoded) {
                    if let event = DockerEvent.parse(line) { onEvent(event) }
                }
                if chunks.finished { return }
            }
        }
        thread.name = "wisp.docker.events"
        thread.qualityOfService = .utility
        thread.start()
        return stream
    }
}

/// The few POSIX calls a Unix-socket client needs.
enum UnixSocket {
    /// `timeout` 0 waits for ever (the event stream).
    static func connect(_ path: String, timeout: Int) throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw DockerError.notRunning }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else {
            close(fd)
            throw DockerError.notRunning
        }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
            buffer[bytes.count] = 0
        }
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        if timeout > 0 {
            var time = timeval(tv_sec: timeout, tv_usec: 0)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))
            setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))
        }
        let length = socklen_t(MemoryLayout<sockaddr_un>.size)
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, length) }
        }
        guard result == 0 else {
            close(fd)
            throw DockerError.notRunning
        }
        return fd
    }

    static func write(_ data: Data, to fd: Int32) throws {
        try data.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let written = Darwin.write(fd, buffer.baseAddress! + offset, buffer.count - offset)
                guard written > 0 else { throw DockerError.badAnswer }
                offset += written
            }
        }
    }

    /// `nil` at the end of the stream.
    static func read(_ fd: Int32) throws -> Data? {
        var buffer = [UInt8](repeating: 0, count: 16 * 1024)
        let count = Darwin.read(fd, &buffer, buffer.count)
        if count == 0 { return nil }
        guard count > 0 else { throw DockerError.badAnswer }
        return Data(buffer[0..<count])
    }
}
