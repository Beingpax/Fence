import SwiftUI

/// Slide all the way to lock; let go early and it slides back.
/// The Mac and the iPhone each bring their own `SlideFeel` and `Grab`.
struct SlideToLock: View {
    private static let height = SlideFeel.height
    /// Long enough to read before the screen moves on.
    private static let shown = 1.5

    let title: String
    /// Where a padlock on the same screen reads how far it is.
    var pull: Binding<CGFloat>?
    /// What it says once locked, or nothing if it couldn't.
    let lock: () -> LockWords?
    let done: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHeld = false
    @State private var words: LockWords?
    @State private var along: CGFloat = 0
    @State private var width: CGFloat = 340

    private var reach: CGFloat { max(1, width - Self.height) }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(SlideFeel.base).overlay { Capsule().fill(SlideFeel.track) }
            Hint(text: "Slide to \(title.prefix(1).lowercased() + title.dropFirst())", glints: words == nil && !isHeld && !reduceMotion)
                .padding(.leading, Self.height + 6).padding(.trailing, 20)
                .opacity(words == nil ? 1 - min(1, along * 2.2) : 0)
            Capsule().fill(Palette.accentSolid.gradient).frame(width: Self.height + along * reach)
            Text(words?.text ?? "").font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.leading, 20).padding(.trailing, Self.height + 6)
            thumb.offset(x: along * reach)
        }
        .frame(height: Self.height)
        .clipShape(.capsule)
        .overlay {
            Grab { along in
                isHeld = true
                move(to: min(max(0, along / reach), 1))
            } letGo: { flick in
                isHeld = false
                if let flick, along > 0.88 || (along > 0.5 && flick > 900) { shut() } else { slideBack() }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: Int(along * 8)) { if isHeld { SlideFeel.tick() } }
        .allowsHitTesting(words == nil)
        .accessibilityElement()
        .accessibilityLabel(words?.text ?? title)
        .accessibilityAddTraits(words == nil ? .isButton : .isStaticText)
        // Sliding isn't possible for everyone, so it's never the only way.
        .accessibilityAction(.default, shut)
    }

    private var thumb: some View {
        Circle().fill(.white).shadow(color: .black.opacity(0.18), radius: 4, y: 1)
            .overlay {
                Image(systemName: words?.symbol ?? (pull == nil ? "lock.open.fill" : "arrow.forward"))
                    .font(.system(size: SlideFeel.icon, weight: .semibold)).foregroundStyle(Palette.accentSolid)
                    .contentTransition(.symbolEffect(.replace.magic(fallback: .downUp), options: .speed(2)))
            }
            .padding(SlideFeel.gap)
            .frame(width: Self.height, height: Self.height)
    }

    private func move(to place: CGFloat) {
        guard words == nil else { return }
        along = place
        pull?.wrappedValue = place
    }

    private func slideBack() {
        guard words == nil else { return }
        guard along > 0.03 else { return nudge() }
        withAnimation(.spring(duration: 0.4, bounce: 0.15)) { move(to: 0) }
    }

    /// A tap shows which way it goes.
    private func nudge() {
        guard words == nil else { return }
        withAnimation(.easeOut(duration: 0.18)) { move(to: 0.12) } completion: { withAnimation(.spring(duration: 0.45, bounce: 0.35)) { if !isHeld { move(to: 0) } } }
    }

    private func shut() {
        guard words == nil else { return }
        guard let said = lock() else { return slideBack() }
        SlideFeel.locked(saying: said.text)
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0.2)) {
            move(to: 1)
            words = said
        }
        Task {
            try? await Task.sleep(for: .seconds(Self.shown))
            done()
        }
    }
}

/// The words on the track, with a light running over them.
private struct Hint: View {
    let text: String
    let glints: Bool
    @State private var hasCrossed = false

    var body: some View {
        words.foregroundStyle(.secondary)
            .overlay {
                if glints {
                    words.foregroundStyle(.primary).mask {
                        GeometryReader { space in
                            LinearGradient(colors: [.clear, .black, .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: space.size.width * 0.45)
                                .offset(x: space.size.width * (hasCrossed ? 1.6 : -0.6))
                        }
                    }
                    .onAppear { withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { hasCrossed = true } }
                    .onDisappear { hasCrossed = false }
                }
            }
            .frame(maxWidth: .infinity)
    }

    private var words: some View {
        Text(text).font(.system(.title3, design: .rounded, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
    }
}

/// What the slider says once it's locked.
struct LockWords: Equatable {
    var text: String
    var symbol = "lock.fill"

    init(_ text: String, symbol: String = "lock.fill") { (self.text, self.symbol) = (text, symbol) }
}
