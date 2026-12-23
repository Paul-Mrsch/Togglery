import AppKit
import SwiftUI
import ToggleryCore

/// Covers every screen in black until a click, so that dust and marks are easy to see.
final class ScreenCleanSwitch: SwitchItem {
    let id = SwitchID("screenClean")
    var title: String { L("Clean Screen") }
    let symbol = "bubbles.and.sparkles"
    let kind = SwitchKind.action
    var onChange: (@MainActor () -> Void)?

    private static let limit = Duration.seconds(300)

    private let lock = KeyboardLock()
    private var windows: [NSWindow] = []
    private var expiry: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?

    func readState() async -> SwitchState { SwitchState() }

    func apply(on: Bool) async throws {
        guard windows.isEmpty else { return }
        // Works without the permission too: the keyboard just stays active.
        let isLocked = lock.start()
        windows = NSScreen.screens.map { screen in
            let window = CoverWindow(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.backgroundColor = .black
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.onExit = { [weak self] in self?.stop() }
            window.contentView = NSHostingView(rootView: CoverView(isKeyboardLocked: isLocked))
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            return window
        }
        windows.first?.makeKey()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: Self.limit)
            if !Task.isCancelled { self?.stop() }
        }
        // A screen plugged in or removed would be left uncovered.
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    private func stop() {
        expiry?.cancel()
        expiry = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        lock.stop()
        windows.forEach { $0.close() }
        windows = []
    }

    /// A panel that does not activate the app receives the very first click, which must be enough to exit.
    private final class CoverWindow: NSPanel {
        var onExit: (() -> Void)?
        override var canBecomeKey: Bool { true }
        override func sendEvent(_ event: NSEvent) {
            switch event.type {
            case .leftMouseUp, .rightMouseUp, .keyDown: onExit?()
            default: super.sendEvent(event)
            }
        }
    }

    private struct CoverView: View {
        let isKeyboardLocked: Bool
        @State private var showsHelp = true

        var body: some View {
            VStack(spacing: 8) {
                Text(L("Click to exit")).font(.title2)
                if isKeyboardLocked { Text(L("The keyboard is locked too.")).foregroundStyle(.secondary) }
            }
            .foregroundStyle(.white)
            .opacity(showsHelp ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .environment(\.colorScheme, .dark)
            .task {
                try? await Task.sleep(for: .seconds(4))
                withAnimation(.easeOut(duration: 1)) { showsHelp = false }
            }
        }
    }
}
