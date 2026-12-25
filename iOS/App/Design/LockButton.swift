import SwiftUI

struct LockButton: View {
    static let size: CGFloat = 88
    static let symbolSize: CGFloat = 34

    let title: String
    var next = "Done"
    var leadsOn = false
    let lock: () -> LockWords
    var covered: () -> Void = {}
    var leaving: () -> Void = {}

    @State private var moment = LockMoment()
    @State private var place = Place()
    @State private var isDone = false
    @State private var letGo = false

    var body: some View {
        VStack(spacing: 14) {
            Text("\(letGo ? "Keep holding" : "Hold") to \(title.prefix(1).lowercased() + title.dropFirst())")
                .font(.rounded(.headline, .semibold))
                .contentTransition(.opacity)
                .multilineTextAlignment(.center)
                .accessibilityHidden(true)
            Circle().fill(Palette.accentSolid.gradient)
                .frame(width: Self.size, height: Self.size)
                .overlay { Image(systemName: "lock.open.fill").font(.system(size: Self.symbolSize, weight: .semibold)).foregroundStyle(.white) }
                .background { Marker(place: place) }
                .contentShape(.circle.inset(by: -8))
                .onLongPressGesture(minimumDuration: LockMoment.seconds, maximumDistance: 120, perform: shut) { isHeld in
                    guard !isDone else { return }
                    if isHeld { moment.fill(from: place.onScreen) } else { moment.drain(); withAnimation { letGo = true } }
                }
                .accessibilityElement()
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isButton)
                // Holding isn't possible for everyone, so it's never the only way.
                .accessibilityAction(.default, shut)
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(!isDone)
        // Taken away mid-hold, it never hears the finger lift.
        .onDisappear { if !isDone { moment.drain() } }
    }

    private func shut() {
        guard !isDone else { return }
        isDone = true
        moment.shut(lock(), from: place.onScreen, next: next, leadsOn: leadsOn, covered: covered, leaving: leaving)
    }

    /// iOS draws a short sheet a little smaller than its own size.
    private final class Place {
        weak var view: UIView?
        @MainActor var onScreen: CGRect { view.map { $0.convert($0.bounds, to: nil) } ?? .zero }
    }

    private struct Marker: UIViewRepresentable {
        let place: Place
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            place.view = view
            return view
        }
        func updateUIView(_ view: UIView, context: Context) {}
    }
}

extension FenceBlock {
    @MainActor var lockTitle: String {
        switch lock.method {
        case .duration: "Lock for \(BlockLock.name(lock.duration))"
        case .untilTime: "Lock until \(lock.untilTime.date(on: .now).formatted(date: .omitted, time: .shortened))"
        case .place: "Lock at \(schedule.place?.title ?? "this place")"
        case .typing: "Lock with a code"
        case .none: "Switch on"
        }
    }
}
