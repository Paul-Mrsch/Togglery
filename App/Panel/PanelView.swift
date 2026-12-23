import SwiftUI
import Switches
import ToggleryCore

struct PanelView: View {
    @Environment(SwitchStore.self) private var store
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 8) {
            if store.visibleItems.isEmpty {
                Text(L("No switch selected. Add some in Settings."))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(24)
            } else {
                switch store.layout {
                case .list: SwitchList()
                case .grid: SwitchGrid()
                }
            }
            if let id = store.pendingConfirmation, let item = store.item(id), let question = item.confirmation {
                Banner(symbol: item.symbol, text: question) {
                    Button(L("Cancel")) { store.cancelConfirmation() }
                    Button(L("Confirm"), role: .destructive) {
                        Task { await store.activate(id, confirmed: true) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
            }
            if let failure = store.failure {
                Banner(symbol: "exclamationmark.triangle", text: failure.message) {
                    Button(L("Dismiss")) { store.dismissFailure() }
                }
            }
            Divider()
            footer
        }
        .padding(10)
        .frame(width: 330)
        .task { await store.refreshVisible() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            Task { await store.refreshVisible() }
        }
        .onDisappear {
            store.cancelConfirmation()
            store.dismissFailure()
        }
    }

    private var footer: some View {
        HStack {
            Button(L("Settings…"), systemImage: "gearshape") {
                NSApp.activate()
                openSettings()
            }
            Spacer()
            Button(L("Quit Togglery"), systemImage: "power") { NSApp.terminate(nil) }
                .labelStyle(.iconOnly)
                .help(L("Quit Togglery"))
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
    }
}

/// A question or an error, inside the panel: an alert would close it.
private struct Banner<Actions: View>: View {
    let symbol: String
    let text: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(text, systemImage: symbol)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); actions }
                .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: .rect(cornerRadius: 10))
    }
}
