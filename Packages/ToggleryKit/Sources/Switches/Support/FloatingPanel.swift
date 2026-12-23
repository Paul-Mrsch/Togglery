import AppKit
import Observation
import SwiftUI

/// A small window above everything else, for what must stay reachable once the menu bar panel is closed.
@MainActor
final class FloatingPanel {
    private let panel: NSPanel

    init(_ content: some View) {
        panel = NSPanel(contentRect: .zero, styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: content.fixedSize())
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
    }

    func show() {
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.maxY - panel.frame.height - 24))
        }
        panel.orderFrontRegardless()
    }

    func close() { panel.close() }
}

/// Asks whether to keep a change that could leave the screen unreadable. No answer means no.
@MainActor
enum KeepChangePrompt {
    static func ask(_ question: String, seconds: Int = 15) async -> Bool {
        let countdown = Countdown(seconds)
        let panel = FloatingPanel(PromptView(question: question, countdown: countdown))
        panel.show()
        defer { panel.close() }
        // Counts here and not in the view, so that the change is reverted even if the window cannot be shown.
        while countdown.answer == nil, countdown.remaining > 0 {
            for _ in 0..<10 where countdown.answer == nil { try? await Task.sleep(for: .milliseconds(100)) }
            countdown.remaining -= 1
        }
        return countdown.answer ?? false
    }

    @MainActor @Observable
    fileprivate final class Countdown {
        var remaining: Int
        var answer: Bool?
        init(_ seconds: Int) { remaining = seconds }
    }

    private struct PromptView: View {
        let question: String
        let countdown: Countdown

        var body: some View {
            VStack(spacing: 12) {
                Text(question).font(.headline)
                Text(L("Reverting in %d s", countdown.remaining)).monospacedDigit().foregroundStyle(.secondary)
                HStack {
                    Button(L("Revert")) { countdown.answer = false }
                    Button(L("Keep")) { countdown.answer = true }.buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
        }
    }
}
