import Foundation
import Network

/// Speaks enough of Home Assistant's WebSocket protocol, on this Mac only. Like the real one, it refuses request
/// numbers that do not grow, follows everything when given an empty list, and replies before sending the states.
actor FakeServer {
    static let token = "test-token"

    private let listener: NWListener
    private var clients: [ObjectIdentifier: Client] = [:]
    private(set) var signIns = 0
    private(set) var calls: [String] = []
    private var states: [String: [String: Any]]
    /// Still connected, but no longer answers.
    private var isSilent = false
    private let greeting: String

    private struct Client {
        let connection: NWConnection
        var isSignedIn = false
        var lastID = 0
        var subscriptions: [Int: Set<String>] = [:]
    }

    private static var home: [String: [String: Any]] { [
        "light.kitchen": ["s": "off", "a": ["friendly_name": "Kitchen", "brightness": NSNull(), "supported_color_modes": ["brightness"]]],
        "light.hall": ["s": "on", "a": ["friendly_name": "Hall", "supported_color_modes": ["onoff"]]],
        "switch.coffee": ["s": "off", "a": ["friendly_name": "Coffee machine"]],
        "input_boolean.guests": ["s": "on", "a": ["friendly_name": "Guests"]],
        "scene.movie": ["s": "unknown", "a": ["friendly_name": "Movie night"]],
        "script.goodnight": ["s": "off", "a": ["friendly_name": "Good night"]],
        "switch.garden": ["s": "unavailable", "a": ["friendly_name": "Garden pump"]],
        "lock.front_door": ["s": "locked", "a": ["friendly_name": "Front door"]],
        "sensor.power": ["s": "12", "a": ["friendly_name": "Power", "brightness": "odd"]],
    ] }

    init(port: NWEndpoint.Port = .any, greeting: String = "auth_required") throws {
        self.greeting = greeting
        states = Self.home
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
        parameters.allowLocalEndpointReuse = true
        let socket = NWProtocolWebSocket.Options()
        socket.autoReplyPing = true
        parameters.defaultProtocolStack.applicationProtocols.insert(socket, at: 0)
        listener = try NWListener(using: parameters)
    }

    /// Returns the port.
    func start() async -> UInt16 {
        listener.newConnectionHandler = { connection in Task { await self.accept(connection) } }
        await withCheckedContinuation { (ready: CheckedContinuation<Void, Never>) in
            listener.stateUpdateHandler = { [listener] state in
                guard case .ready = state else { return }
                listener.stateUpdateHandler = nil
                ready.resume()
            }
            listener.start(queue: .global())
        }
        return listener.port!.rawValue
    }

    func stop() {
        listener.cancel()
        dropClients()
    }

    func dropClients() {
        for client in clients.values { client.connection.forceCancel() }
        clients = [:]
    }

    func beSilent(_ silent: Bool) { isSilent = silent }

    /// A change made elsewhere, for example with a wall switch.
    func change(_ id: String, state: String? = nil, attributes: [String: Any] = [:], removing: [String] = []) {
        if let state { states[id]?["s"] = state }
        var all = states[id]?["a"] as? [String: Any] ?? [:]
        all.merge(attributes) { $1 }
        removing.forEach { all[$0] = nil }
        states[id]?["a"] = all
        var plus: [String: Any] = [:]
        if let state { plus["s"] = state }
        if !attributes.isEmpty { plus["a"] = attributes }
        var change: [String: Any] = ["+": plus]
        if !removing.isEmpty { change["-"] = ["a": removing] }
        notify(id, ["c": [id: change]])
    }

    func setBrightness(_ id: String, _ value: Int?) {
        change(id, state: value == nil ? "off" : "on", attributes: ["brightness": value ?? NSNull()])
    }

    func rename(_ id: String, _ name: String) { change(id, attributes: ["friendly_name": name]) }

    func remove(_ id: String) {
        states[id] = nil
        notify(id, ["r": [id]])
    }

    private func notify(_ id: String, _ event: [String: Any]) {
        for (key, client) in clients {
            for (subscription, ids) in client.subscriptions where ids.isEmpty || ids.contains(id) {
                send(["id": subscription, "type": "event", "event": event], to: key)
            }
        }
    }

    // MARK: Messages

    private func accept(_ connection: NWConnection) {
        let key = ObjectIdentifier(connection)
        clients[key] = Client(connection: connection)
        connection.start(queue: .global())
        send(["type": greeting, "ha_version": "2026.12.0"], to: key)
        receive(key)
    }

    private func receive(_ key: ObjectIdentifier) {
        clients[key]?.connection.receiveMessage { data, _, _, error in
            Task { await self.received(data, error, from: key) }
        }
    }

    private func received(_ data: Data?, _ error: NWError?, from key: ObjectIdentifier) {
        guard error == nil, let data, !data.isEmpty,
              let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { clients[key] = nil; return }
        if !isSilent { handle(message, from: key) }
        receive(key)
    }

    private func handle(_ message: [String: Any], from key: ObjectIdentifier) {
        let type = message["type"] as? String ?? ""
        guard clients[key]?.isSignedIn == true else {
            signIns += 1
            let isValid = type == "auth" && message["access_token"] as? String == Self.token
            clients[key]?.isSignedIn = isValid
            send(["type": isValid ? "auth_ok" : "auth_invalid"], to: key)
            return
        }
        let id = message["id"] as? Int ?? 0
        guard id > clients[key]!.lastID else { return fail(id, "Identifier values have to increase.", key) }
        clients[key]!.lastID = id
        switch type {
        case "ping": send(["id": id, "type": "pong"], to: key)
        case "get_states":
            succeed(id, states.map { ["entity_id": $0.key, "state": $0.value["s"]!, "attributes": $0.value["a"]!] }, key)
        case "subscribe_entities":
            let ids = Set(message["entity_ids"] as? [String] ?? [])
            clients[key]!.subscriptions[id] = ids
            succeed(id, NSNull(), key)
            send(["id": id, "type": "event", "event": ["a": states.filter { ids.isEmpty || ids.contains($0.key) }]], to: key)
        case "unsubscribe_events":
            clients[key]!.subscriptions[message["subscription"] as? Int ?? 0] = nil
            succeed(id, NSNull(), key)
        case "call_service": callService(id, message, key)
        default: fail(id, "Unknown command.", key)
        }
    }

    private func callService(_ id: Int, _ message: [String: Any], _ key: ObjectIdentifier) {
        let entity = (message["target"] as? [String: Any])?["entity_id"] as? String ?? ""
        let domain = message["domain"] as? String ?? "", service = message["service"] as? String ?? ""
        let brightness = (message["service_data"] as? [String: Any])?["brightness"] as? Int
        calls.append(["\(domain).\(service)", entity, brightness.map(String.init)].compactMap(\.self).joined(separator: " "))
        guard states[entity] != nil else { return fail(id, "Entity not found: \(entity)", key) }
        // The new state comes before the reply, as with the real server.
        if domain == "light", entity == "light.kitchen" {
            setBrightness(entity, service == "turn_on" ? brightness ?? 255 : nil)
        } else if !["scene", "script"].contains(domain) {
            change(entity, state: service == "turn_on" ? "on" : "off")
        }
        succeed(id, ["context": ["id": "x"]], key)
    }

    private func succeed(_ id: Int, _ result: Any, _ key: ObjectIdentifier) {
        send(["id": id, "type": "result", "success": true, "result": result], to: key)
    }

    private func fail(_ id: Int, _ text: String, _ key: ObjectIdentifier) {
        send(["id": id, "type": "result", "success": false, "error": ["code": "error", "message": text]], to: key)
    }

    private func send(_ message: [String: Any], to key: ObjectIdentifier) {
        let context = NWConnection.ContentContext(identifier: "message", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
        clients[key]?.connection.send(
            content: try! JSONSerialization.data(withJSONObject: message), contentContext: context, completion: .idempotent
        )
    }
}
