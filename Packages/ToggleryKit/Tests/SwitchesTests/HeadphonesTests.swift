import Foundation
import Testing
@testable import Switches

/// Stand in for Bluetooth's own objects: macOS stops a test that creates one without the permission.
private final class FakeDevice: NSObject {
    @objc(registerForDisconnectNotification:selector:)
    func register(_ observer: Any, selector: Selector) -> Any? { nil }
}

private final class FakeNotification: NSObject {
    @objc func unregister() {}
}

@MainActor
struct HeadphonesTests {
    /// macOS calls from its own queue, for example when headphones connect while the Mac starts.
    @Test(arguments: ["connected:device:", "disconnected:device:"])
    func connectionsMayBeToldFromAnyThread(selector: String) async {
        var observer: ConnectionObserver?
        await withCheckedContinuation { continuation in
            observer = ConnectionObserver(registers: false) { continuation.resume() }
            nonisolated(unsafe) let target: NSObject? = observer
            DispatchQueue.global().async {
                _ = target?.perform(Selector(selector), with: FakeNotification(), with: FakeDevice())
            }
        }
        withExtendedLifetime(observer) {}
    }
}
