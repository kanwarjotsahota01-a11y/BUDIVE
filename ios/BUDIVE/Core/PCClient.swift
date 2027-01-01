import Foundation
import Network

/// Where the user's PC is, and the code that proves this phone may control it.
struct PCAddress: Codable, Equatable {
    static let defaultPort: UInt16 = 8787

    var host: String
    var port: UInt16
    var code: String

    /// Accepts `192.168.1.20`, `192.168.1.20:8787` or `my-pc.local`.
    /// The link is not encrypted, so public internet addresses are refused.
    init(address: String, code: String) throws {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let scheme = text.range(of: "://") { text = String(text[scheme.upperBound...]) }
        text = String(text.prefix { $0 != "/" })
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard let first = parts.first, !first.isEmpty, parts.count <= 2 else { throw PCError.badAddress }
        var port = Self.defaultPort
        if parts.count == 2 {
            guard let value = UInt16(parts[1]), value > 0 else { throw PCError.badAddress }
            port = value
        }
        let host = String(first)
        guard Self.isPrivate(host) else { throw PCError.publicAddress }
        let clean = Self.normalize(code)
        guard clean.count >= 16 else { throw PCError.badCode }
        self.host = host
        self.port = port
        self.code = clean
    }

    static func normalize(_ code: String) -> String {
        code.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    static func isPrivate(_ host: String) -> Bool {
        if host.hasSuffix(".local") || host.hasSuffix(".ts.net") { return true }
        let octets = host.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ $0.map { (0...255).contains($0) } ?? false }) else { return false }
        let a = octets[0]!, b = octets[1]!
        return a == 10 || a == 127
            || (a == 172 && (16...31).contains(b))
            || (a == 192 && b == 168)
            || (a == 100 && (64...127).contains(b)) // Tailscale
    }
}

enum PCError: LocalizedError, Equatable {
    case badAddress, publicAddress, badCode, notPaired, unreachable, timedOut, wrongCode, badReply
    case server(String)

    var errorDescription: String? {
        switch self {
        case .badAddress: "That PC address doesn't look right. It should look like 192.168.1.20."
        case .publicAddress: "Use your PC's home network or Tailscale address. Public internet addresses are blocked for safety."
        case .badCode: "The pairing code has 16 letters and numbers. Check the BUDIVE Phone window on your PC."
        case .notPaired: "Connect your PC first in Settings."
        case .unreachable: "Can't reach your PC. Keep the BUDIVE Phone window open on it, and use the same Wi-Fi."
        case .timedOut: "Your PC didn't answer in time. Check its screen: BUDIVE may be waiting for your approval there."
        case .wrongCode: "Your PC refused the pairing code. Pair again in Settings."
        case .badReply: "Your PC sent a reply BUDIVE couldn't read."
        case .server(let message): message
        }
    }
}

/// The small part of HTTP/1.1 the PC server speaks. It closes the connection after each reply.
enum HTTPWire {
    static func post(path: String, host: String, token: String, body: Data) -> Data {
        let head = "POST \(path) HTTP/1.1\r\nHost: \(host)\r\nAuthorization: Bearer \(token)\r\n"
            + "Content-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        return Data(head.utf8) + body
    }

    static func parse(_ raw: Data) throws -> (status: Int, body: Data) {
        guard let split = raw.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: raw[raw.startIndex..<split.lowerBound], encoding: .utf8),
              let line = head.components(separatedBy: "\r\n").first else { throw PCError.badReply }
        let parts = line.split(separator: " ")
        guard parts.count >= 2, let status = Int(parts[1]) else { throw PCError.badReply }
        return (status, Data(raw[split.upperBound...]))
    }
}

/// Something that can run BUDIVE desktop tools. Tests use a fake one.
protocol PCControlling {
    func call(_ tool: String, _ arguments: [String: Any]) async throws -> String
}

extension PCControlling {
    func act(_ action: PCAction) async throws -> String {
        try await call("desktop_act", ["tool": action.tool, "args": action.args])
    }
    func observe() async throws -> String { try await call("desktop_observe", ["max_nodes": 90]) }
    func stop() async throws { _ = try await call("desktop_stop", [:]) }
}

/// Talks to `budive mcp --http` on the user's PC.
struct PCClient: PCControlling {
    let address: PCAddress

    func call(_ tool: String, _ arguments: [String: Any]) async throws -> String {
        let message: [String: Any] = [
            "jsonrpc": "2.0", "id": 1, "method": "tools/call",
            "params": ["name": tool, "arguments": arguments],
        ]
        let body = try JSONSerialization.data(withJSONObject: message)
        let request = HTTPWire.post(path: "/mcp", host: address.host, token: address.code, body: body)
        // Actions can wait for an approval on the PC screen.
        let raw = try await exchange(request, timeout: tool == "desktop_act" ? 90 : 20)
        let (status, reply) = try HTTPWire.parse(raw)
        return try Self.text(status: status, body: reply)
    }

    static func text(status: Int, body: Data) throws -> String {
        if status == 401 || status == 403 { throw PCError.wrongCode }
        guard status == 200, let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            throw PCError.badReply
        }
        if let error = json["error"] as? [String: Any] {
            throw PCError.server(error["message"] as? String ?? "Your PC reported an error.")
        }
        guard let result = json["result"] as? [String: Any],
              let content = result["content"] as? [[String: Any]] else { throw PCError.badReply }
        let text = content.compactMap { $0["text"] as? String }.joined(separator: "\n")
        if result["isError"] as? Bool == true { throw PCError.server(text) }
        return text
    }

    private func exchange(_ request: Data, timeout: TimeInterval) async throws -> Data {
        guard let port = NWEndpoint.Port(rawValue: address.port) else { throw PCError.badAddress }
        let options = NWProtocolTCP.Options()
        options.connectionTimeout = 8
        let connection = NWConnection(
            host: NWEndpoint.Host(address.host), port: port, using: NWParameters(tls: nil, tcp: options))
        let job = Exchange(connection: connection, request: request)
        return try await withTaskCancellationHandler {
            try await job.run(timeout: timeout)
        } onCancel: {
            job.finish(.failure(CancellationError()))
        }
    }
}

/// One request and its reply. Every callback runs on `queue`, and only the first result counts.
private final class Exchange: @unchecked Sendable {
    private let connection: NWConnection
    private let request: Data
    private let queue = DispatchQueue(label: "budive.pc")
    private var continuation: CheckedContinuation<Data, Error>?
    private var early: Result<Data, Error>?
    private var received = Data()
    private var connected = false

    init(connection: NWConnection, request: Data) {
        self.connection = connection
        self.request = request
    }

    func run(timeout: TimeInterval) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { self.begin(continuation, timeout: timeout) }
        }
    }

    func finish(_ result: Result<Data, Error>) {
        queue.async { self.complete(result) }
    }

    private func begin(_ continuation: CheckedContinuation<Data, Error>, timeout: TimeInterval) {
        if let early { return continuation.resume(with: early) }
        self.continuation = continuation
        connection.stateUpdateHandler = { [self] state in
            switch state {
            case .ready:
                connected = true
                connection.send(content: request, completion: .contentProcessed { [self] error in
                    if error != nil { complete(.failure(PCError.unreachable)) }
                })
                receive()
            case .waiting(.posix(.ECONNREFUSED)), .failed: complete(.failure(PCError.unreachable))
            default: break
            }
        }
        connection.start(queue: queue)
        // `.waiting` can last forever while iOS shows the local network prompt or Wi-Fi is off.
        queue.asyncAfter(deadline: .now() + 12) { [self] in
            if !connected { complete(.failure(PCError.unreachable)) }
        }
        queue.asyncAfter(deadline: .now() + timeout) { [self] in complete(.failure(PCError.timedOut)) }
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [self] data, _, done, error in
            if let data { received.append(data) }
            if received.count > 4_000_000 { return complete(.failure(PCError.badReply)) }
            if done || error != nil {
                complete(received.isEmpty ? .failure(PCError.unreachable) : .success(received))
            } else {
                receive()
            }
        }
    }

    private func complete(_ result: Result<Data, Error>) {
        guard early == nil else { return }
        early = result
        connection.stateUpdateHandler = nil
        connection.cancel()
        continuation?.resume(with: result)
        continuation = nil
    }
}
