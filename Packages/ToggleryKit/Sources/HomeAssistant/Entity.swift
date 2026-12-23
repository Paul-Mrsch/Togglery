import Foundation

/// Something Home Assistant controls, as far as Togglery needs to know it.
public struct HomeAssistantEntity: Identifiable, Equatable, Sendable {
    /// The kinds that Togglery offers. Locks, alarms, doors and gates are left out on purpose.
    public enum Domain: String, CaseIterable, Sendable {
        case light, `switch`, inputBoolean = "input_boolean", scene, script

        /// Runs once, instead of being on or off.
        public var isAction: Bool { self == .scene || self == .script }
    }

    public let id: String
    public let domain: Domain
    public internal(set) var state: String
    public internal(set) var name: String
    /// From 0 to 1. Nil when off, or when the light has no brightness.
    public internal(set) var brightness: Double?
    public internal(set) var isDimmable = false

    public var isOn: Bool { state == "on" }
    /// Home Assistant's own word for a device that does not answer.
    public var isAvailable: Bool { state != "unavailable" }

    /// Nil for the kinds that Togglery does not offer.
    init?(id: String, state: String, attributes: Attributes) {
        guard let domain = Self.domain(of: id) else { return nil }
        self.id = id
        self.domain = domain
        self.state = state
        name = id
        apply(attributes)
    }

    public static func domain(of id: String) -> Domain? {
        id.split(separator: ".").first.flatMap { Domain(rawValue: String($0)) }
    }

    mutating func apply(_ attributes: Attributes) {
        if let value = attributes.name { name = value ?? id }
        if let value = attributes.brightness { brightness = value.map { min(1, max(0, $0 / 255)) } }
        if let value = attributes.colorModes { isDimmable = domain == .light && (value ?? []).contains { $0 != "onoff" && $0 != "unknown" } }
    }

    mutating func remove(attributes keys: [String]) {
        for key in keys.compactMap({ Attributes.Key(rawValue: $0) }) {
            switch key {
            case .name: name = id
            case .brightness: brightness = nil
            case .colorModes: isDimmable = false
            }
        }
    }
}

/// The attributes Togglery reads. The outer optional is nil when the server did not mention the attribute,
/// the inner one when it said that it has no value: a light that is off has a null brightness.
struct Attributes: Decodable {
    enum Key: String, CodingKey {
        case name = "friendly_name", brightness, colorModes = "supported_color_modes"
    }

    var name: String??
    var brightness: Double??
    var colorModes: [String]??

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        // An unexpected type counts as no value, rather than losing the whole message.
        if values.contains(.name) { name = .some(try? values.decode(String.self, forKey: .name)) }
        if values.contains(.brightness) { brightness = .some(try? values.decode(Double.self, forKey: .brightness)) }
        if values.contains(.colorModes) { colorModes = .some(try? values.decode([String].self, forKey: .colorModes)) }
    }
}

/// One message of `subscribe_entities`: what was added, changed and removed.
struct EntityChanges: Decodable, Sendable {
    struct Added: Decodable { let s: String; let a: Attributes }
    struct Changed: Decodable {
        struct Plus: Decodable { let s: String?; let a: Attributes? }
        struct Minus: Decodable { let a: [String]? }
        let plus: Plus?
        let minus: Minus?
        enum CodingKeys: String, CodingKey { case plus = "+", minus = "-" }
    }

    let a: [String: Added]?
    let c: [String: Changed]?
    let r: [String]?

    /// Returns the entities that are different.
    func apply(to entities: inout [String: HomeAssistantEntity]) -> Set<String> {
        let before = entities
        for (id, added) in a ?? [:] { entities[id] = HomeAssistantEntity(id: id, state: added.s, attributes: added.a) }
        for (id, change) in c ?? [:] {
            if let state = change.plus?.s { entities[id]?.state = state }
            if let attributes = change.plus?.a { entities[id]?.apply(attributes) }
            if let keys = change.minus?.a { entities[id]?.remove(attributes: keys) }
        }
        for id in r ?? [] { entities[id] = nil }
        let mentioned = Set((a ?? [:]).keys).union((c ?? [:]).keys).union(r ?? [])
        return mentioned.filter { entities[$0] != before[$0] }
    }
}
