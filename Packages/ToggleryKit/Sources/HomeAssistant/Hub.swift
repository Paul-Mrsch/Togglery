import Foundation
import Network
import Observation

/// Stays connected to a server and keeps the followed entities up to date.
@MainActor
@Observable
public final class HomeAssistantHub {
    public enum Status: Equatable, Sendable {
        case off, connecting, connected
        /// Tries again by itself, except when the token was refused.
        case failed(HomeAssistantError)
    }

    public struct Timing: Sendable {
        public var reply: Duration = .seconds(10)
        public var ping: Duration = .seconds(30)
        /// The last one is repeated.
        public var retries: [Duration] = [1, 2, 5, 10, 30].map { .seconds($0) }
        public init() {}
    }

    public private(set) var status = Status.off
    /// The followed entities only.
    public private(set) var entities: [String: HomeAssistantEntity] = [:]

    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private var followed: [String] = []
    @ObservationIgnored private var connection: Connection?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var pause: Task<Void, Never>?
    @ObservationIgnored private var observers: [String: @MainActor () -> Void] = [:]
    @ObservationIgnored private var network: NWPathMonitor?

    public init(timing: Timing = Timing()) { self.timing = timing }

    // MARK: Connection

    public func start(_ address: HomeAssistantAddress, token: String) {
        stop()
        setStatus(.connecting)
        work = Task { await run(address, token) }
        watchNetwork()
    }

    public func stop() {
        work?.cancel()
        work = nil
        pause?.cancel()
        network?.cancel()
        network = nil
        if let connection { Task { await connection.close() } }
        connection = nil
        entities = [:]
        setStatus(.off)
    }

    /// Shows a problem found before connecting.
    public func fail(_ error: HomeAssistantError) {
        stop()
        setStatus(.failed(error))
    }

    /// Waits for the outcome of the first attempt.
    public func settle(limit: Duration = .seconds(5)) async {
        let start = ContinuousClock.now
        while status == .connecting, ContinuousClock.now - start < limit, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func run(_ address: HomeAssistantAddress, _ token: String) async {
        var attempt = 0
        while !Task.isCancelled {
            let connection = Connection(address, replyLimit: timing.reply)
            var failure = HomeAssistantError.disconnected
            do {
                try await connection.open(token: token)
                // Stopped in the meantime, maybe to use another server.
                guard !Task.isCancelled else { return await connection.close() }
                self.connection = connection
                attempt = 0
                let pings = keepAlive(connection)
                defer { pings.cancel() }
                let ids = followed
                try await connection.follow(ids)
                // Otherwise connected once the states are known.
                if ids.isEmpty, !Task.isCancelled { setStatus(.connected) }
                for try await update in connection.updates {
                    guard !Task.isCancelled else { break }
                    apply(update)
                }
            } catch {
                failure = HomeAssistantError(error)
            }
            await connection.close()
            guard !Task.isCancelled else { return }
            self.connection = nil
            setStatus(.failed(failure))
            if failure == .tokenRefused { return }
            let delay = timing.retries[min(attempt, timing.retries.count - 1)]
            attempt += 1
            let pause = Task { _ = try? await Task.sleep(for: delay) }
            self.pause = pause
            await pause.value
        }
    }

    /// A connection can die without a word, for example while the Mac sleeps.
    private func keepAlive(_ connection: Connection) -> Task<Void, Never> {
        Task { [timing] in
            while !Task.isCancelled {
                guard (try? await Task.sleep(for: timing.ping)) != nil else { return }
                await Self.check(connection)
            }
        }
    }

    private static func check(_ connection: Connection) async {
        do { try await connection.ping() } catch { await connection.close(HomeAssistantError(error)) }
    }

    /// Back home, or awake again: no need to wait for the next attempt.
    private func watchNetwork() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in
                guard let self else { return }
                self.pause?.cancel()
                if let connection = self.connection { await Self.check(connection) }
            }
        }
        monitor.start(queue: .main)
        network = monitor
    }

    // MARK: Entities

    /// Called when this entity, or the connection, changes.
    public func observe(_ id: String, _ handler: (@MainActor () -> Void)?) { observers[id] = handler }

    public func follow(_ ids: [String]) async {
        guard ids != followed else { return }
        followed = ids
        for id in entities.keys where !ids.contains(id) { entities[id] = nil }
        // If this fails, the connection is about to be replaced, and the next one follows the new list.
        if let connection {
            do {
                try await connection.follow(ids)
                // No state will come to tell that the connection is ready.
                if ids.isEmpty, followed.isEmpty, status == .connecting { setStatus(.connected) }
            } catch { await connection.close(HomeAssistantError(error)) }
        }
    }

    /// Every entity that Togglery can offer, by name.
    public func allEntities() async throws -> [HomeAssistantEntity] {
        guard let connection else { throw HomeAssistantError.disconnected }
        return try await connection.allEntities().sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func apply(_ update: EntityUpdate) {
        var new = update.isInitial ? [:] : entities
        let changed = update.changes.apply(to: &new)
        entities = new
        if status != .connected { setStatus(.connected) } else {
            for id in update.isInitial ? Set(observers.keys) : changed { observers[id]?() }
        }
    }

    private func setStatus(_ new: Status) {
        guard status != new else { return }
        status = new
        for observer in observers.values { observer() }
    }

    // MARK: Actions

    /// Turns on or off, or runs a scene or a script.
    public func turn(_ id: String, on: Bool) async throws {
        try await callService(on ? "turn_on" : "turn_off", id)
    }

    /// From 0 to 1. Zero turns the light off.
    public func setBrightness(_ level: Double, _ id: String) async throws {
        guard level > 0 else { return try await turn(id, on: false) }
        try await callService("turn_on", id, data: ["brightness": max(1, Int((min(1, level) * 255).rounded()))])
    }

    private func callService(_ service: String, _ id: String, data: [String: Int]? = nil) async throws {
        guard let connection else { throw HomeAssistantError.disconnected }
        guard let domain = HomeAssistantEntity.domain(of: id) else { return }
        try await connection.call(Command(
            type: "call_service", domain: domain.rawValue, service: service, service_data: data, target: .init(entity_id: id)
        ))
    }
}
