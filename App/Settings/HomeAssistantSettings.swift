import HomeAssistant
import SwiftUI
import Switches

struct HomeAssistantSettings: View {
    @Environment(HomeAssistantService.self) private var home
    @State private var address = ""
    @State private var token = ""
    @State private var error: String?
    @State private var isConnecting = false
    @State private var asksToForget = false

    var body: some View {
        Form {
            Section {
                TextField(L("Address"), text: $address, prompt: Text(verbatim: "http://homeassistant.local:8123"))
                SecureField(L("Access token"), text: $token, prompt: Text(verbatim: home.address == nil ? "" : "••••••••"))
                if HomeAssistantAddress(address)?.isExposed == true {
                    Label(L("This address is not encrypted: on the internet, others could read your token. Use an https address."), systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.orange)
                }
                HStack {
                    status
                    Spacer()
                    if home.address != nil {
                        Button(L("Forget This Server"), role: .destructive) { asksToForget = true }
                    }
                    Button(L("Connect"), action: connect)
                        .keyboardShortcut(.defaultAction)
                        .disabled(isConnecting || address.isEmpty || (token.isEmpty && home.address == nil))
                }
            } header: {
                Text(L("Server"))
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("In Home Assistant, open your profile, then Security, and create a long-lived access token. It is kept in your Keychain."))
                    Text(L("If macOS asks, allow Togglery to find devices on your local network."))
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            if home.hub.status == .connected, home.address != nil { EntityList() }
        }
        .formStyle(.grouped)
        .onAppear { address = home.address ?? "" }
        .confirmationDialog(L("Forget this server, its token and the chosen entities?"), isPresented: $asksToForget) {
            Button(L("Forget This Server"), role: .destructive, action: forget)
        }
    }

    @ViewBuilder private var status: some View {
        if isConnecting {
            ProgressView().controlSize(.small)
        } else if let error {
            Text(error).font(.callout).foregroundStyle(.red)
        } else if home.address != nil {
            if let problem = home.hub.status.problem {
                Label(problem, systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
            } else {
                Label(L("Connected"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
    }

    private func connect() {
        isConnecting = true
        error = nil
        Task {
            do {
                try await home.connect(to: address, token: token)
                address = home.address ?? address
                token = ""
            } catch { self.error = error.localizedDescription }
            isConnecting = false
        }
    }

    private func forget() {
        Task {
            await home.disconnect()
            address = ""
            token = ""
            error = nil
        }
    }
}

/// Every entity of the server, to choose those that become switches.
private struct EntityList: View {
    @Environment(HomeAssistantService.self) private var home
    @State private var entities: [HomeAssistantEntity] = []
    @State private var error: String?
    @State private var search = ""

    private var found: [HomeAssistantEntity] {
        search.isEmpty ? entities : entities.filter {
            $0.name.localizedStandardContains(search) || $0.id.localizedStandardContains(search)
        }
    }

    var body: some View {
        Section {
            HStack {
                TextField(L("Search"), text: $search, prompt: Text(L("Search"))).labelsHidden()
                Button(L("Refresh"), systemImage: "arrow.clockwise") { Task { await load() } }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            if let error { Text(error).foregroundStyle(.red) } else if !search.isEmpty, found.isEmpty {
                Text(L("No result.")).foregroundStyle(.secondary)
            }
        } footer: {
            Text(L("Locks, alarms and doors are not offered.")).font(.caption).foregroundStyle(.secondary)
        }
        .task { await load() }
        ForEach(HomeAssistantEntity.Domain.allCases, id: \.self) { domain in
            let entities = found.filter { $0.domain == domain }
            if !entities.isEmpty {
                Section(title(domain)) {
                    ForEach(entities) { entity in
                        Toggle(isOn: Binding(
                            get: { home.isChosen(entity.id) },
                            set: { isOn in Task { await home.choose(entity, isOn) } }
                        )) {
                            Text(entity.name)
                            Text(entity.id)
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            }
        }
    }

    private func load() async {
        do {
            entities = try await home.hub.allEntities()
            error = nil
        } catch { self.error = HomeAssistantHub.Status.failed(error as? HomeAssistantError ?? .disconnected).problem }
    }

    private func title(_ domain: HomeAssistantEntity.Domain) -> String {
        switch domain {
        case .light: L("Lights")
        case .switch: L("Plugs and switches")
        case .inputBoolean: L("Virtual switches")
        case .scene: L("Scenes")
        case .script: L("Scripts")
        }
    }
}
