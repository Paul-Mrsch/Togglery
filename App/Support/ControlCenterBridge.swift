import Foundation
import Observation
import os
import Switches
import ToggleryCore
import WidgetKit

/// Shares the switches with the Control Center extension and carries out its requests.
@MainActor
final class ControlCenterBridge {
    private let store: SwitchStore
    private let link: ControlLink
    private let logger = Logger(subsystem: "com.pmareschi.togglery", category: "control-center")
    private var published: [ControlSwitch] = []
    private var isReady = false
    private var isHandling = false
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
        Task {
            // Sharing states before they are all known would show switches as off.
            await store.refreshAll()
            isReady = true
            publishOnChange()
            // The extension may have opened the app for this.
            await handleRequests()
        }
    }

    // MARK: Requests

    private func handleRequests() async {
        guard isReady, !isHandling else { return }
        isHandling = true
        defer { isHandling = false }
        // Others may arrive in the meantime.
        while let pending = link.pendingRequests().first {
            let id = SwitchID(pending.request.id)
            logger.info("request \(id.rawValue, privacy: .public) \(String(describing: pending.request.isOn), privacy: .public)")
            if let isOn = pending.request.isOn {
                await set(id, isOn)
                publish()
                link.finish(pending)
                // Shown last: Control Center must not wait for the user to read it.
                Task { OutsidePanel.showFailure(of: id, store: store) }
            } else {
                link.finish(pending)
                guard store.item(id)?.kind == .action else { continue }
                Task { await OutsidePanel.activate(id, store: store) }
            }
        }
    }

    private func set(_ id: SwitchID, _ isOn: Bool) async {
        // The app may have just been opened for this, and not be connected yet.
        await store.item(id)?.prepare()
        await store.refresh(id)
        guard store.item(id)?.kind == .toggle, store.state(id).isOn != isOn else { return }
        await store.activate(id, confirmed: true)
    }

    // MARK: States

    private func publishOnChange() {
        withObservationTracking { publish() } onChange: { [weak self] in
            Task { @MainActor in self?.publishOnChange() }
        }
    }

    private func publish() {
        let states = store.items.compactMap { item -> ControlSwitch? in
            // Control Center has no control that offers a choice.
            guard item.kind != .picker else { return nil }
            let state = store.state(item.id)
            return ControlSwitch(
                id: item.id.rawValue, title: item.title, symbol: item.symbol, kind: item.kind == .toggle ? .toggle : .action,
                isOn: state.isOn, isAvailable: state.isAvailable
            )
        }
        guard states != published else { return }
        do {
            try link.writeStates(states)
            published = states
            ControlCenter.shared.reloadAllControls()
        } catch {
            logger.error("states not shared: \(error.localizedDescription, privacy: .public)")
        }
    }
}
