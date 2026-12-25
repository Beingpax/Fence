import SwiftUI

struct LockWords: Equatable {
    var name: String
    var title = "Locked"
    var line: String
    var isShut = true
}

extension FenceBlock {
    func lockWords(at now: Date) -> LockWords {
        if let end = lock.engagedUntil, end > now { return LockWords(name: name, line: "Until \(Self.clock(end, from: now))") }
        if let place = schedule.place, lock.method == .place {
            return isThere ? LockWords(name: name, line: "Until you leave \(place.title)")
                : LockWords(name: name, title: "All set", line: "It locks when you get to \(place.title)", isShut: false)
        }
        return LockWords(name: name, line: "Until you type the code")
    }
}

/// In a window of its own, since the button may be on a sheet.
@MainActor
@Observable
final class LockMoment {
    enum Phase { case resting, filling, shut, leaving }

    static let seconds = 1.1

    private(set) var phase = Phase.resting
    private(set) var words: LockWords?
    fileprivate var button = CGRect.zero
    fileprivate var next = "Done"
    fileprivate var leadsOn = false
    fileprivate var leaving: () -> Void = {}
    @ObservationIgnored private var window: UIWindow?
    @ObservationIgnored private var isHeld = false

    private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    /// The window takes no touches, so the hold carries on underneath.
    func fill(from button: CGRect) {
        guard phase == .resting else { return }
        isHeld = true
        Haptics.shared.filling(for: Self.seconds)
        Task {
            await opened(from: button)
            guard isHeld, phase == .resting else { return }
            withAnimation(.timingCurve(0.45, 0, 0.75, 0.7, duration: Self.seconds - Self.firstFrame)) { phase = .filling }
        }
    }

    func drain() {
        guard isHeld, phase == .resting || phase == .filling else { return }
        isHeld = false
        Haptics.shared.stop()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.35)) { phase = .resting } completion: { [self] in
            if phase == .resting, !isHeld { close() }
        }
    }

    func shut(_ words: LockWords, from button: CGRect, next: String, leadsOn: Bool, covered: @escaping () -> Void, leaving: @escaping () -> Void) {
        guard phase == .resting || phase == .filling else { return }
        isHeld = false
        (self.next, self.leadsOn, self.leaving) = (next, leadsOn, leaving)
        Task {
            if phase == .resting {
                await opened(from: button)
                withAnimation(.smooth(duration: 0.4)) { phase = .filling }
                try? await Task.sleep(for: .seconds(0.4))
            }
            Haptics.shared.locked()
            Sounds.reward()
            // It's locked either way, so without a window the page still moves on.
            guard let window else { covered(); leaving(); return }
            window.isUserInteractionEnabled = true
            window.accessibilityViewIsModal = true
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.55, bounce: 0.35)) { (self.words, phase) = (words, .shut) }
            covered()
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    func leave() {
        guard phase == .shut else { return }
        Haptics.shared.tap()
        leaving()
        withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .smooth(duration: 0.55)) { phase = .leaving } completion: { [self] in close() }
    }

    private static let firstFrame = 0.04

    /// Drawn once as the button alone, so there's something to grow from.
    private func opened(from button: CGRect) async {
        if window == nil { open(from: button) }
        try? await Task.sleep(for: .seconds(Self.firstFrame))
    }

    private func open(from button: CGRect) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        self.button = button
        let window = UIWindow(windowScene: scene)
        let root = UIHostingController(rootView: LockMomentView(moment: self))
        root.view.backgroundColor = .clear
        window.overrideUserInterfaceStyle = scene.keyWindow?.traitCollection.userInterfaceStyle ?? .unspecified
        window.rootViewController = root
        window.windowLevel = .normal + 1
        window.isUserInteractionEnabled = false
        window.isHidden = false
        self.window = window
    }

    private func close() {
        window?.isHidden = true
        window = nil
    }
}

private struct LockMomentView: View {
    let moment: LockMoment

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rest = CGRect.zero
    @ScaledMetric(relativeTo: .largeTitle) private var big = 116
    @ScaledMetric(relativeTo: .largeTitle) private var headline = 46

    private var isFull: Bool { moment.phase == .filling || moment.phase == .shut }
    private var isShut: Bool { moment.phase == .shut || moment.phase == .leaving }

    var body: some View {
        GeometryReader { space in
            ZStack {
                Rectangle().fill(Palette.accentSolid.gradient)
                page
            }
            .mask { hole(space.size) }
            .opacity(isFull || !reduceMotion ? 1 : 0)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private func hole(_ size: CGSize) -> some View {
        if reduceMotion {
            Rectangle()
        } else {
            let center = CGPoint(x: moment.button.midX, y: moment.button.midY)
            let reach = hypot(max(center.x, size.width - center.x), max(center.y, size.height - center.y)) + 8
            let small = moment.phase == .leaving ? 0 : moment.button.width
            Circle().frame(width: isFull ? reach * 2 : small, height: isFull ? reach * 2 : small).position(center)
        }
    }

    private var page: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            lock.padding(.bottom, 26)
            VStack(spacing: 6) {
                Text(moment.words?.title ?? "Locked").font(.system(size: min(headline, 68), weight: .bold, design: .rounded)).minimumScaleFactor(0.6)
                Text(moment.words?.line ?? " ").font(.rounded(.title2, .semibold))
                Text(moment.words?.name ?? " ").font(.rounded(.headline, .medium)).opacity(0.85).padding(.top, 4)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .opacity(isShut ? 1 : 0)
            .offset(y: isShut || reduceMotion ? 0 : 24)
            Spacer(minLength: 0)
            Spacer(minLength: 0)
            Button { moment.leave() } label: {
                HStack(spacing: 10) {
                    Text(moment.next)
                    if moment.leadsOn { Image(systemName: "arrow.forward").imageScale(.medium).accessibilityHidden(true) }
                }
                .font(.rounded(.title3, .bold))
                .foregroundStyle(Palette.accentSolid)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(.white, in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(PressableStyle())
            .lumiLooksOver(.cheer, scale: 0.9, x: 34)
            .opacity(isShut ? 1 : 0)
            .offset(y: isShut || reduceMotion ? 0 : 60)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .padding(.bottom, 44)
        .column()
    }

    private var lock: some View {
        let size = min(big, 150), isHome = moment.phase == .resting && !reduceMotion && rest != .zero
        return Color.clear.frame(height: size * 1.3)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rest = $0 }
            .background { if moment.phase == .shut, !reduceMotion { ForEach(0..<2, id: \.self) { Ring(delay: Double($0) * 0.14) } } }
            .overlay {
                Image(systemName: moment.words?.isShut == false ? "location.fill" : isShut ? "lock.fill" : "lock.open.fill")
                    .font(.system(size: size, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace.downUp))
                    .scaleEffect(isHome ? LockButton.symbolSize / size : isShut || reduceMotion ? 1 : 0.84)
                    .offset(x: isHome ? moment.button.midX - rest.midX : 0, y: isHome ? moment.button.midY - rest.midY : 0)
            }
            .accessibilityHidden(true)
    }
}

private struct Ring: View {
    let delay: Double
    @State private var isOut = false

    var body: some View {
        Circle().strokeBorder(.white.opacity(isOut ? 0 : 0.55), lineWidth: 3)
            .frame(width: 150, height: 150)
            .scaleEffect(isOut ? 3.6 : 0.8)
            .onAppear { withAnimation(.easeOut(duration: 0.9).delay(delay)) { isOut = true } }
    }
}
