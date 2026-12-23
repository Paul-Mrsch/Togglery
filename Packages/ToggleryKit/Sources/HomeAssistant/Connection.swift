import Foundation

public enum HomeAssistantError: Error, Equatable, Sendable {
    /// The server refused the token. Trying again could get this Mac banned.
    case tokenRefused
    case unreachable
    case certificate
    /// Something answers at this address, but not Home Assistant.
    case notHomeAssistant
    case timedOut
    case disconnected
    /// The server understood and said no, with its own explanation.
    case refused(String)

    init(_ error: any Error) {
        if let error = error as? HomeAssistantError { self = error; return }
        self = switch (error as? URLError)?.code {
        case .timedOut: .timedOut
        case .badServerResponse, .redirectToNonExistentLocation, .httpTooManyRedirects: .notHomeAssistant
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid, .secureConnectionFailed: .certificate
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .notConnectedToInternet: .unreachable
        default: .disconnected
        }
    }
}

struct Command: Encodable, Sendable {
    struct Target: Encodable { let entity_id: String }

    var id = 0
    let type: String
    var entity_ids: [String]?
    var subscription: Int?
    var domain: String?
    var service: String?
    var service_data: [String: Int]?
    var target: Target?
}

struct EntityUpdate: Sendable {
    /// The full state of every followed entity, sent once after subscribing.
    let isInitial: Bool
    let changes: EntityChanges
}

/// One WebSocket session, from sign-in to its end. It is never reused.
actor Connection {
    /// Ends with an error when the connection is lost.
    nonisolated let updates: AsyncThrowingStream<EntityUpdate, any Error>
    private let updatesInput: AsyncThrowingStream<EntityUpdate, any Error>.Continuation

    private let session: URLSession
    private let socket: URLSessionWebSocketTask
    private let replyLimit: Duration
    private var lastID = 0
    private var waiting: [Int: CheckedContinuation<Data, any Error>] = [:]
    private var subscription: Int?
    private var expectsInitial = false
    private var closedBy: HomeAssistantError?

    init(_ address: HomeAssistantAddress, replyLimit: Duration) {
        self.replyLimit = replyLimit
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
        socket = session.webSocketTask(with: address.webSocketURL)
        // The list of all entities can be larger than the default limit of 1 MB.
        socket.maximumMessageSize = 64 << 20
        (updates, updatesInput) = AsyncThrowingStream.makeStream()
    }

    /// The token must only ever reach the server that the user typed.
    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
        ) async -> URLRequest? { nil }
    }

    // MARK: Start and end

    func open(token: String) async throws {
        let limit = Task {
            try await Task.sleep(for: replyLimit)
            close(.timedOut)
        }
        defer { limit.cancel() }
        do {
            socket.resume()
            guard try await receiveEnvelope().type == "auth_required" else { throw HomeAssistantError.notHomeAssistant }
            let message = try JSONEncoder().encode(["type": "auth", "access_token": token])
            try await socket.send(.string(String(decoding: message, as: UTF8.self)))
            switch try await receiveEnvelope().type {
            case "auth_ok": break
            case "auth_invalid": throw HomeAssistantError.tokenRefused
            default: throw HomeAssistantError.notHomeAssistant
            }
        } catch {
            close(HomeAssistantError(error))
            throw closedBy ?? .disconnected
        }
        Task { await self.read() }
    }

    func close(_ reason: HomeAssistantError = .disconnected) {
        guard closedBy == nil else { return }
        closedBy = reason
        socket.cancel(with: .goingAway, reason: nil)
        // Also releases the session's delegate.
        session.invalidateAndCancel()
        for reply in waiting.values { reply.resume(throwing: reason) }
        waiting = [:]
        updatesInput.finish(throwing: reason)
    }

    // MARK: Requests

    /// Follows these entities instead of the previous ones.
    func follow(_ ids: [String]) async throws {
        let previous = subscription
        subscription = nil
        if let previous { try await call(Command(type: "unsubscribe_events", subscription: previous)) }
        // Home Assistant takes an empty list for all entities.
        guard !ids.isEmpty else { return }
        try await call(Command(type: "subscribe_entities", entity_ids: ids)) { id in
            subscription = id
            expectsInitial = true
        }
    }

    func allEntities() async throws -> [HomeAssistantEntity] {
        struct Reply: Decodable {
            struct State: Decodable { let entity_id: String; let state: String; let attributes: Attributes }
            let result: [State]
        }
        let data = try await call(Command(type: "get_states"))
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw HomeAssistantError.notHomeAssistant }
        return reply.result.compactMap { .init(id: $0.entity_id, state: $0.state, attributes: $0.attributes) }
    }

    func ping() async throws { try await call(Command(type: "ping")) }

    /// `willSend` learns the number of the request, before any reply can come.
    @discardableResult
    func call(_ command: Command, willSend: (Int) -> Void = { _ in }) async throws -> Data {
        if let closedBy { throw closedBy }
        // Home Assistant wants growing numbers: nothing may suspend between here and the sending.
        lastID += 1
        let id = lastID
        var command = command
        command.id = id
        let message = String(decoding: try JSONEncoder().encode(command), as: UTF8.self)
        willSend(id)
        let limit = Task {
            try await Task.sleep(for: replyLimit)
            reply(to: id, .failure(.timedOut))
        }
        defer { limit.cancel() }
        return try await withCheckedThrowingContinuation { continuation in
            waiting[id] = continuation
            socket.send(.string(message)) { error in
                guard let error else { return }
                Task { await self.reply(to: id, .failure(HomeAssistantError(error))) }
            }
        }
    }

    private func reply(to id: Int, _ result: Result<Data, HomeAssistantError>) {
        waiting.removeValue(forKey: id)?.resume(with: result.mapError { $0 })
    }

    // MARK: Messages

    private struct Envelope: Decodable {
        struct Failure: Decodable { let message: String? }
        let type: String
        var id: Int?
        var success: Bool?
        var error: Failure?
        var data = Data()
        enum CodingKeys: CodingKey { case type, id, success, error }
    }

    private func receiveEnvelope() async throws -> Envelope {
        let data = switch try await socket.receive() {
        case .string(let text): Data(text.utf8)
        case .data(let data): data
        @unknown default: Data()
        }
        guard var envelope = try? JSONDecoder().decode(Envelope.self, from: data) else { throw HomeAssistantError.notHomeAssistant }
        envelope.data = data
        return envelope
    }

    private func read() async {
        do {
            while closedBy == nil { handle(try await receiveEnvelope()) }
        } catch {
            close(HomeAssistantError(error))
        }
    }

    private func handle(_ message: Envelope) {
        guard let id = message.id else { return }
        switch message.type {
        case "pong": reply(to: id, .success(message.data))
        case "result":
            reply(to: id, message.success == true ? .success(message.data) : .failure(.refused(message.error?.message ?? "")))
        case "event" where id == subscription:
            struct Event: Decodable { let event: EntityChanges }
            guard let event = try? JSONDecoder().decode(Event.self, from: message.data) else { return }
            updatesInput.yield(EntityUpdate(isInitial: expectsInitial, changes: event.event))
            expectsInitial = false
        default: break
        }
    }
}
