import Foundation

/// Xcode's DerivedData folder. Only what Xcode itself created there is counted or deleted: a custom
/// location can be any folder, including one that also holds the user's own files.
public struct DerivedDataFolder: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    /// `custom` is Xcode's `IDECustomDerivedDataLocation`. A relative one lives in each project, so there is no single folder.
    public init?(home: URL, custom: String?) {
        guard let custom, !custom.isEmpty else {
            url = home.appending(path: "Library/Developer/Xcode/DerivedData", directoryHint: .isDirectory)
            return
        }
        let path = (custom as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else { return nil }
        url = URL(filePath: path, directoryHint: .isDirectory)
    }

    private static let sharedCaches: Set<String> = [
        "ModuleCache.noindex", "SDKStatCaches.noindex", "SymbolCache.noindex", "CompilationCache.noindex",
    ]

    public func removableItems() -> [URL] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        let children = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys))) ?? []
        return children.filter { child in
            guard let values = try? child.resourceValues(forKeys: keys),
                  values.isDirectory == true, values.isSymbolicLink != true else { return false }
            return Self.sharedCaches.contains(child.lastPathComponent) || Self.isProjectFolder(child)
        }
    }

    /// Xcode writes the path of the project in an `info.plist` at the root of each folder.
    private static func isProjectFolder(_ folder: URL) -> Bool {
        guard let data = try? Data(contentsOf: folder.appending(path: "info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return false }
        return plist["WorkspacePath"] is String
    }

    public func size() -> Int64 {
        removableItems().reduce(0) { $0 + Self.size(of: $1) }
    }

    private static func size(of folder: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey]
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys)) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in files {
            total += Int64((try? file.resourceValues(forKeys: keys))?.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    /// Returns the names that could not be deleted, usually because Xcode is building.
    public func clean() -> [String] {
        removableItems().compactMap { item in
            do { try FileManager.default.removeItem(at: item); return nil } catch { return item.lastPathComponent }
        }
    }
}
