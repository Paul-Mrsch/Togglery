import Foundation
import Testing
@testable import Switches

struct LocalizationTests {
    private static let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../..").standardizedFileURL

    private func table(_ language: String) throws -> [String: String] {
        let url = Self.root.appending(path: "Packages/ToggleryKit/Sources/Switches/Resources/\(language).lproj/Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    /// Every `L("…")` in the package and the app must exist in both languages, with the same placeholders.
    @Test func everyTextIsTranslated() throws {
        let english = try table("en"), french = try table("fr")
        var used = Set<String>()
        for folder in ["Packages/ToggleryKit/Sources", "App", "Controls"] {
            guard let files = FileManager.default.enumerator(at: Self.root.appending(path: folder), includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in files where file.pathExtension == "swift" {
                let source = try String(contentsOf: file, encoding: .utf8)
                for match in source.matches(of: /\bL\("((?:[^"\\]|\\.)*)"/) { used.insert(String(match.output.1)) }
            }
        }
        #expect(used.count > 30)
        #expect(used.subtracting(english.keys).sorted() == [])
        #expect(used.subtracting(french.keys).sorted() == [])
        let placeholder = /%[@d]/
        for (key, value) in french {
            #expect(key.matches(of: placeholder).map { String($0.output) } == value.matches(of: placeholder).map { String($0.output) }, "\(key)")
        }
    }
}
