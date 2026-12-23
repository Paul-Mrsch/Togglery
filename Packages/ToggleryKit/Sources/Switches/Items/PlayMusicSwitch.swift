import AppKit
import ToggleryCore

final class PlayMusicSwitch: SwitchItem {
    let id = SwitchID("playMusic")
    var title: String { L("Play Music") }
    let symbol = "music.note"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    private struct Player { let bundleID: String; let name: String }
    private static let players = [
        Player(bundleID: "com.spotify.client", name: "Spotify"),
        Player(bundleID: "com.apple.Music", name: "Music"),
    ]

    private var running: [Player] {
        Self.players.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundleID).isEmpty }
    }

    func readState() async -> SwitchState {
        for player in running where await Automation.isAllowed(player.bundleID) {
            guard await isPlaying(player) else { continue }
            let track = try? await Automation.run(
                "tell application id \"\(player.bundleID)\" to (artist of current track) & \" – \" & (name of current track)",
                appName: player.name
            )
            return SwitchState(isOn: true, detail: track ?? player.name)
        }
        return SwitchState()
    }

    func apply(on: Bool) async throws {
        let running = running
        guard let first = running.first else { throw SwitchError(L("Open Music or Spotify first.")) }
        if on {
            try await Automation.run("tell application id \"\(first.bundleID)\" to play", appName: first.name)
        } else {
            for player in running where await isPlaying(player) {
                try await Automation.run("tell application id \"\(player.bundleID)\" to pause", appName: player.name)
            }
        }
        try await Task.sleep(for: .milliseconds(300))
    }

    private func isPlaying(_ player: Player) async -> Bool {
        let script = "tell application id \"\(player.bundleID)\" to (player state is playing)"
        return (try? await Automation.run(script, appName: player.name)) == "true"
    }
}
