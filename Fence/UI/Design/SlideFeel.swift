import AppKit
import SwiftUI

/// How the slider is on the Mac; `UI/SlideToLock.swift` draws it.
@MainActor enum SlideFeel {
    static let height: CGFloat = 46
    static let gap: CGFloat = 4
    static let icon: CGFloat = 16
    /// Clear, so the track is darker than a white sheet and the grey popover alike.
    static let base = Color.clear
    static let track = Color(nsColor: .systemFill)

    /// Felt on a Force Touch trackpad, nothing with a mouse.
    static func tick() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }

    static func locked(saying words: String) {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        if Preferences.playNudgeSounds { NudgeSound.playReward() }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: words, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

/// Drag the thumb across, or hold the right arrow key.
struct Grab: NSViewRepresentable {
    let moved: (CGFloat) -> Void
    /// How fast it was going, or nothing if it was never picked up.
    let letGo: (CGFloat?) -> Void

    func makeNSView(context: Context) -> Track { Track() }
    func updateNSView(_ track: Track, context: Context) { track.grab = self }

    final class Track: NSView {
        var grab: Grab?
        private var start: CGFloat?
        private var gliding: Task<Void, Never>?

        override var acceptsFirstResponder: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        /// So a slide works even when it's also what brings the window forward.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            toolTip = "Drag it across, or hold the right arrow key"
            Task { [weak self] in self?.window?.makeFirstResponder(self) }
        }

        override func resetCursorRects() {
            addCursorRect(NSRect(x: 0, y: 0, width: bounds.height, height: bounds.height), cursor: .openHand)
        }

        private func place(_ event: NSEvent) -> CGFloat { convert(event.locationInWindow, from: nil).x }

        override func mouseDown(with event: NSEvent) {
            stopGliding()
            start = place(event) < bounds.height * 1.3 ? place(event) : nil
        }

        override func mouseDragged(with event: NSEvent) {
            if let start { grab?.moved(place(event) - start) }
        }

        override func mouseUp(with event: NSEvent) {
            mouseDragged(with: event)
            grab?.letGo(start == nil ? nil : 0)
            start = nil
        }

        override func keyDown(with event: NSEvent) {
            guard event.specialKey == .rightArrow else { return super.keyDown(with: event) }
            guard gliding == nil, start == nil else { return }
            gliding = Task { [weak self] in
                let began = ContinuousClock.now
                while !Task.isCancelled, let self {
                    let along = min(1, (ContinuousClock.now - began) / .seconds(0.9))
                    grab?.moved(along * (bounds.width - bounds.height))
                    if along == 1 { grab?.letGo(0); return }
                    try? await Task.sleep(for: .seconds(1.0 / 60))
                }
            }
        }

        override func keyUp(with event: NSEvent) {
            guard event.specialKey == .rightArrow else { return super.keyUp(with: event) }
            if stopGliding() { grab?.letGo(0) }
        }

        override func resignFirstResponder() -> Bool {
            if stopGliding() { grab?.letGo(nil) }
            return true
        }

        @discardableResult private func stopGliding() -> Bool {
            defer { gliding = nil }
            gliding?.cancel()
            return gliding != nil
        }
    }
}
