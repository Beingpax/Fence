import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// How the slider is on the iPhone; `Fence/UI/SlideToLock.swift` draws it.
@MainActor enum SlideFeel {
    static let height: CGFloat = 68
    static let gap: CGFloat = 5
    static let icon: CGFloat = 24
    /// Solid, for the lists that scroll behind it.
    static let base = Palette.card
    static let track = Color(uiColor: .systemFill)

    static func tick() { Haptics.shared.tick() }

    static func locked(saying words: String) {
        Haptics.shared.locked()
        Sounds.reward()
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(string: words, attributes: [.accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.high]))
    }
}

/// Takes the drag at the first touch and keeps it, or a sheet does the moment a thumb drifts down.
/// A plain view, since a recognizer handed to SwiftUI misses the slide right after one that slid back.
struct Grab: UIViewRepresentable {
    final class Recognizer: UIPanGestureRecognizer {
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesBegan(touches, with: event)
            if state == .possible { state = .began }
        }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
    }

    @MainActor final class Coordinator: NSObject {
        var grab: Grab
        private var isOnThumb = false
        init(_ grab: Grab) { self.grab = grab }

        @objc func dragged(_ recognizer: Recognizer) {
            guard let track = recognizer.view else { return }
            switch recognizer.state {
            case .began: isOnThumb = recognizer.location(in: track).x < track.bounds.height * 1.3
            case .changed: if isOnThumb { grab.moved(recognizer.translation(in: track).x) }
            case .ended: grab.letGo(isOnThumb ? recognizer.velocity(in: track).x : nil)
            default: grab.letGo(nil)
            }
        }
    }

    let moved: (CGFloat) -> Void
    /// How fast it was going, or nothing if a call or an alert cut in.
    let letGo: (CGFloat?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let track = UIView(), recognizer = Recognizer(target: context.coordinator, action: #selector(Coordinator.dragged))
        recognizer.maximumNumberOfTouches = 1
        track.addGestureRecognizer(recognizer)
        return track
    }

    func updateUIView(_ track: UIView, context: Context) { context.coordinator.grab = self }
}

extension SlideToLock {
    static func title(for hold: Hold?, block: FenceBlock? = nil, at now: Date) -> String {
        guard let hold else {
            guard let place = block?.schedule.place else { return block?.nextStart(after: now).map { "Lock from \(FenceBlock.clock($0, from: now))" } ?? "Switch on" }
            return "Lock at \(place.title)"
        }
        return switch hold.end {
        case .at(let end): "Lock until \(FenceBlock.clock(end, from: now))"
        case .leaving(let place): "Lock at \(place.title)"
        case .later: "Lock"
        case nil: "Lock with a code"
        }
    }
}
