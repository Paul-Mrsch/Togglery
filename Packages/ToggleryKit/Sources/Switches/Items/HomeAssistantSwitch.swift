import Foundation
import HomeAssistant
import ToggleryCore

/// A light, a plug, a scene or a script of the user's home.
public final class HomeAssistantSwitch: SwitchItem {
    public let id: SwitchID
    public let kind: SwitchKind
    public var title: String { entity?.name ?? choice.name }
    public var levelTitle: String? { (entity?.isDimmable ?? choice.isDimmable) ? L("Brightness") : nil }
    public var onChange: (@MainActor () -> Void)? { didSet { observe() } }

    public var symbol: String {
        switch domain {
        case .light: "lightbulb"
        case .switch: "powerplug"
        case .inputBoolean: "switch.2"
        case .scene: "paintpalette"
        case .script: "scroll"
        }
    }

    var entityID: String { choice.id }
    private(set) var choice: HomeAssistantService.Choice
    var onRename: (@MainActor () -> Void)?

    private let domain: HomeAssistantEntity.Domain
    private let hub: HomeAssistantHub
    private var entity: HomeAssistantEntity? { hub.entities[entityID] }

    /// The brightness asked for, shown until the light reports its own.
    private var wantedLevel: Double?
    private var isSending = false
    private var forget: Task<Void, Never>?

    init?(_ choice: HomeAssistantService.Choice, hub: HomeAssistantHub) {
        guard let domain = HomeAssistantEntity.domain(of: choice.id) else { return nil }
        self.choice = choice
        self.domain = domain
        self.hub = hub
        kind = domain.isAction ? .action : .toggle
        // Keyboard shortcuts are saved under this name, which cannot contain a dot.
        id = SwitchID("homeAssistant-" + choice.id.replacing(".", with: "-"))
    }

    private func observe() {
        guard onChange != nil else { return hub.observe(entityID, nil) }
        hub.observe(entityID) { [weak self] in
            self?.updateChoice()
            self?.onChange?()
        }
    }

    private func updateChoice() {
        guard let entity, entity.name != choice.name || entity.isDimmable != choice.isDimmable else { return }
        choice.name = entity.name
        choice.isDimmable = entity.isDimmable
        onRename?()
    }

    public func prepare() async { await hub.settle() }

    public func readState() async -> SwitchState {
        if let problem = hub.status.problem { return SwitchState(availability: .unsupported(problem)) }
        guard let entity else { return SwitchState(availability: .unsupported(L("No longer in Home Assistant."))) }
        guard entity.isAvailable else { return SwitchState(availability: .unsupported(L("This device does not answer."))) }
        guard kind == .toggle else { return SwitchState() }
        let level = entity.isDimmable ? wantedLevel ?? (entity.isOn ? entity.brightness ?? 1 : 0) : nil
        return SwitchState(
            isOn: entity.isOn,
            detail: entity.isOn ? level.map { $0.formatted(.percent.precision(.fractionLength(0))) } : nil, level: level
        )
    }

    public func apply(on: Bool) async throws {
        wantedLevel = nil
        try await send { try await self.hub.turn(self.entityID, on: self.kind == .action || on) }
        guard kind == .toggle else { return }
        // Some devices take a moment to report. Later than that, the state still follows by itself.
        for _ in 0..<40 where entity?.isOn != on { try await Task.sleep(for: .milliseconds(50)) }
    }

    /// The slider moves faster than a lamp: while one value is being sent, only the latest is kept.
    public func setLevel(_ level: Double) async throws {
        wantedLevel = level
        forget?.cancel()
        guard !isSending else { return }
        isSending = true
        defer {
            isSending = false
            forget = Task { [weak self] in
                guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
                self?.wantedLevel = nil
                self?.onChange?()
            }
        }
        var sent: Double?
        while let next = wantedLevel, next != sent {
            sent = next
            do { try await send { try await self.hub.setBrightness(next, self.entityID) } } catch {
                wantedLevel = nil
                throw error
            }
        }
    }

    private func send(_ call: () async throws -> Void) async throws {
        do { try await call() } catch let error as HomeAssistantError { throw SwitchError(error.text) }
    }
}
