import Foundation
import Testing
@testable import ToggleryCore

struct AwakeSessionTests {
    private let now = Date(timeIntervalSince1970: 1_000)

    @Test func endsAfterItsDuration() {
        let session = AwakeSession(minutes: 30, from: now)
        #expect(session.isActive(at: now.addingTimeInterval(1799)))
        #expect(!session.isActive(at: now.addingTimeInterval(1800)))
    }

    @Test func withoutDurationNeverEnds() {
        #expect(AwakeSession(minutes: nil, from: now).isActive(at: .distantFuture))
    }
}

struct VolumeTests {
    private func volume(_ path: String, isInternal: Bool, ejectable: Bool, local: Bool = true) -> Volume {
        Volume(id: path, name: path, url: URL(filePath: path), isInternal: isInternal, isEjectable: ejectable, isLocal: local)
    }

    @Test func onlyExternalLocalVolumesCanBeEjected() {
        #expect(volume("/Volumes/USB", isInternal: false, ejectable: true).canBeEjected)
        #expect(volume("/Volumes/SSD", isInternal: false, ejectable: false).canBeEjected)
        #expect(!volume("/", isInternal: true, ejectable: false).canBeEjected)
        #expect(!volume("/Volumes/Data", isInternal: true, ejectable: false).canBeEjected)
        #expect(!volume("/Volumes/NAS", isInternal: false, ejectable: true, local: false).canBeEjected)
    }
}

struct DerivedDataFolderTests {
    @Test func location() {
        let home = URL(filePath: "/Users/x")
        #expect(DerivedDataFolder(home: home, custom: nil)?.url.path == "/Users/x/Library/Developer/Xcode/DerivedData")
        #expect(DerivedDataFolder(home: home, custom: "/tmp/dd")?.url.path == "/tmp/dd")
        #expect(DerivedDataFolder(home: home, custom: "DerivedData") == nil)
    }

    @Test func cleaningKeepsWhatXcodeDidNotCreate() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appending(path: "togglery-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        let outside = root.appending(path: "outside"), data = root.appending(path: "dd")
        for path in ["App-abc/Build", "ModuleCache.noindex", "MyProject"] {
            try files.createDirectory(at: data.appending(path: path), withIntermediateDirectories: true)
        }
        try files.createDirectory(at: outside, withIntermediateDirectories: true)
        let info = try PropertyListSerialization.data(fromPropertyList: ["WorkspacePath": "/x.xcodeproj"], format: .xml, options: 0)
        try info.write(to: data.appending(path: "App-abc/info.plist"))
        try info.write(to: outside.appending(path: "info.plist"))
        try Data(count: 10_000).write(to: data.appending(path: "App-abc/Build/x.o"))
        try Data(count: 10).write(to: data.appending(path: "MyProject/important.txt"))
        try files.createSymbolicLink(at: data.appending(path: "link"), withDestinationURL: outside)

        let folder = DerivedDataFolder(url: data)
        #expect(folder.size() >= 10_000)
        #expect(folder.clean().isEmpty)
        #expect(try Set(files.contentsOfDirectory(atPath: data.path)) == ["MyProject", "link"])
        #expect(files.fileExists(atPath: outside.appending(path: "info.plist").path))
    }
}
