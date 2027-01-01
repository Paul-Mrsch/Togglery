import Foundation
import Testing
@testable import Switches

struct PermissionTests {
    /// Without them, allowing a single app would look like enough to lock the keyboard.
    @Test func systemOffersTheFullAccessCheck() {
        let names = ["kAXTrustedCheckOptionTargetBundleIdentifier", "kAXTrustedCheckTargetAllApplications"]
        for name in names { #expect((AccessibilityAccess.constant(name) != nil) == Permission.hasOverridePage, "\(name)") }
        #expect(AccessibilityAccess.constant("kAXNothingOfTheKind") == nil)
    }

    @Test func accessibilityPointsToThePageOfThisSystem() {
        let permission = Permission.accessibility
        #expect(permission.title == (Permission.hasOverridePage ? L("System & App Protection Override") : L("Accessibility")))
        #expect(permission.instructions.contains(permission.title))
        #expect(Permission.bluetooth.steps == nil)
    }
}
