import Foundation
import ToggleryCore

final class EjectDisksSwitch: SwitchItem {
    let id = SwitchID("ejectDisks")
    var title: String { L("Eject Disks") }
    let symbol = "eject"
    let kind = SwitchKind.action
    var onChange: (@MainActor () -> Void)?

    private static let excludedKey = "ejectExcludedVolumes"
    private let defaults: UserDefaults
    private let volumes: @Sendable () -> [Volume]

    init(defaults: UserDefaults = .standard, volumes: @escaping @Sendable () -> [Volume] = EjectDisksSwitch.mountedVolumes) {
        self.defaults = defaults
        self.volumes = volumes
    }

    private var excluded: Set<String> {
        get { Set(defaults.stringArray(forKey: Self.excludedKey) ?? []) }
        set { defaults.set(newValue.sorted(), forKey: Self.excludedKey) }
    }

    func readState() async -> SwitchState {
        let volumes = volumes().filter(\.canBeEjected), excluded = excluded
        let count = volumes.count { !excluded.contains($0.id) }
        return SwitchState(
            detail: count == 0 ? L("No disk to eject") : count == 1 ? L("1 disk") : L("%d disks", count),
            options: volumes.map { SwitchOption(id: $0.id, title: $0.name, isSelected: !excluded.contains($0.id)) }
        )
    }

    /// Checked disks are ejected, unchecked ones are left alone.
    func select(option: String) async throws { excluded.formSymmetricDifference([option]) }

    func apply(on: Bool) async throws {
        var failed: [String] = []
        for volume in volumes() where volume.canBeEjected && !excluded.contains(volume.id) {
            // A volume of the same disk may already be gone.
            guard FileManager.default.fileExists(atPath: volume.url.path) else { continue }
            do {
                try await FileManager.default.unmountVolume(at: volume.url, options: [.allPartitionsAndEjectDisk, .withoutUI])
            } catch { failed.append(volume.name) }
        }
        if !failed.isEmpty { throw SwitchError(L("Still in use: %@", failed.formatted(.list(type: .and)))) }
    }

    nonisolated static func mountedVolumes() -> [Volume] {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeUUIDStringKey, .volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsLocalKey,
        ]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: .skipHiddenVolumes) ?? []
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
            return Volume(
                id: values.volumeUUIDString ?? url.path, name: values.volumeName ?? url.lastPathComponent, url: url,
                // Without an answer, assume the disk must not be touched.
                isInternal: values.volumeIsInternal ?? true, isEjectable: values.volumeIsEjectable ?? false,
                isLocal: values.volumeIsLocal ?? false
            )
        }
    }
}
