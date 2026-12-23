import Foundation
import Observation
import Switches
import ToggleryCore
import WidgetKit

/// Shares the switches with the Control Center extension and carries out its requests.
@MainActor
final class ControlCenterBridge {
    private let store: SwitchStore
    private let link: ControlLink
    private var published: [ControlSwitch] = []
    private static weak var current: ControlCenterBridge?

    init?(store: SwitchStore) {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "ToggleryAppGroup") as? String,
              let link = ControlLink(group: group) else { return nil }
        self.store = store
        self.link = link
    }

    func start() {
        Self.current = self
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in Task { @MainActor in await ControlCenterBridge.current?.handleRequests() } },
            ControlLink.requestNotification as CFString, nil, .deliverImmediately
        )
        // Requests left while the app was closed are out of date.
        _ = link.takeRequests()
        Task {
            for item in store.items { await store.refresh(item.id) }
            publishOnChange()
        }
    }

    private func handleRequests() async {
        for request in link.takeRequests() where request.isRecent() {
            let id = SwitchID(request.id)
            await store.refresh(id)
            guard let item = store.item(id), item.kind == .toggle, store.state(id).isOn != request.isOn else { continue }
            await store.activate(id, confirmed: true)
        }
    }

    private func publishOnChange() {
        let states = withObservationTracking {
            store.items.map {
                ControlSwitch(
                    id: $0.id.rawValue, title: $0.title, symbol: $0.symbol,
                    isToggle: $0.kind == .toggle, isOn: store.state($0.id).isOn
                )
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.publishOnChange() }
        }
        guard states != published, (try? link.writeStates(states)) != nil else { return }
        published = states
        ControlCenter.shared.reloadAllControls()
    }
}
