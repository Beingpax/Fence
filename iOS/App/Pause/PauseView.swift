@preconcurrency import FamilyControls
@preconcurrency import ManagedSettings
import SwiftUI

struct PauseView: View {
    enum Step: Equatable { case breath, question, answer(UrgeReason), waiting(Int), open(Int), failed, reward }

    let request: PauseRequest
    let onFinish: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @Environment(\.colorScheme) private var scheme
    @State private var step = Step.breath
    @State private var words: PauseCopy.Line
    @State private var reward = PauseCopy.turnedBackEarly[0]
    @State private var written = WrittenReason()
    @State private var breathStart: Date?
    @State private var landscape = Landscape()
    @State private var canOfferReminder = false
    @FocusState private var writing: Bool

    init(request: PauseRequest, startsAtReward: Bool = false, onFinish: @escaping () -> Void) {
        self.request = request
        self.onFinish = onFinish
        if startsAtReward { _step = State(initialValue: .reward) }
        #if DEBUG
        if let step = DebugLaunch.pauseStep { _step = State(initialValue: step) }
        #endif
        _words = State(initialValue: PauseCopy.pause(visit: request.visits + 1, afterAccess: request.isAfterAccess))
    }

    var body: some View {
        ZStack {
            backdrop
            ZStack(alignment: .topLeading) {
                switch step {
                case .breath: breath.transition(.opacity)
                case .answer(let reason) where !(reason == .needed && canOpen): advice(reason).transition(arriving)
                case .reward: PauseSheet(mood: reward.mood, lumi: 1.5, scheme: scheme) { rewarded }.transition(rising)
                default: PauseSheet(mood: mood, scheme: scheme) { asking }.transition(rising)
                }
                if case .answer = step { back.transition(.opacity) }
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? .easeOut(duration: 0.25) : .smooth(duration: 0.55), value: step)
        .task { await breathe() }
        .onChange(of: step) { _, step in
            switch step {
            case .question: model.answered(request, with: nil)
            case .answer(let reason): model.answered(request, with: reason)
            default: break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            if case .waiting = step { step = .answer(.needed) }
        }
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
    }

    private var arriving: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: 24)), removal: .opacity)
    }

    private var rising: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity) }

    @ViewBuilder private var asking: some View {
        let turning = AnyTransition.asymmetric(insertion: .opacity, removal: .identity)
        switch step {
        case .question: question.transition(turning)
        case .answer: needed.transition(turning)
        case .waiting(let minutes): waiting(minutes).transition(turning)
        case .open(let minutes): open(minutes).transition(turning)
        case .failed: failed.transition(turning)
        case .breath, .reward: EmptyView()
        }
    }

    private var mood: MascotMood {
        switch step {
        case .answer: .thinking
        case .waiting, .open: .resting
        case .failed: .worried
        default: .curious
        }
    }

    private var back: some View {
        RoundButton(symbol: "chevron.backward", label: "Pick a different answer") { written.text = ""; writing = false; step = .question }.padding(.top, 8)
    }

    private var backdrop: some View {
        ZStack {
            LandscapePhoto(landscape: landscape)
            Color.black.opacity(step == .reward ? landscape.scrim * 0.2 : hasWordsOnPicture ? landscape.scrim : landscape.scrim * 0.6)
            LinearGradient(colors: [.black.opacity(0.3), .clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 1), value: step)
    }

    private var hasWordsOnPicture: Bool {
        switch step {
        case .breath: true
        case .answer(let reason): reason != .needed || !canOpen
        default: false
        }
    }

    // MARK: One breath

    private var breath: some View {
        VStack(spacing: 0) {
            whatFor.padding(.top, 12)
            Spacer(minLength: 0)
            ConstellationBreath(start: breathStart, animates: !reduceMotion)
                .frame(height: 340)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                Text(words.title).font(.rounded(.largeTitle, .bold)).revealOnAppear(delay: 0.1)
                Text(words.subtitle).font(.title3).foregroundStyle(.white.opacity(0.8)).revealOnAppear(delay: 0.35)
            }
            .multilineTextAlignment(.center)
            DrainingBar(seconds: AccessPlan.breathSeconds, color: .white).padding(.top, 36).padding(.bottom, 24)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(words.title) \(words.subtitle)")
    }

    private func breathe() async {
        if step == .reward { Sounds.reward(); Haptics.shared.success() }
        guard step == .breath else { return }
        breathStart = .now
        Sounds.pause()
        if !reduceMotion { Haptics.shared.breath() }
        try? await Task.sleep(for: .seconds(AccessPlan.breathSeconds))
        guard !Task.isCancelled, step == .breath else { return }
        step = .question
    }

    @ViewBuilder private var whatFor: some View {
        if let target = request.target {
            TargetLabel(target: target).labelStyle(.iconOnly).fixedSize().scaleEffect(1.8).frame(width: 56, height: 56)
        } else if !request.isPractice {
            Label("Something blocked", systemImage: "hand.raised.fill")
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: .capsule)
        }
    }

    // MARK: One question

    private var question: some View {
        VStack(spacing: 20) {
            sheetTitle("What brought you here?")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: largeType ? 1 : 2), spacing: 10) {
                ForEach(Array(UrgeReason.allCases.enumerated()), id: \.element) { index, reason in
                    AnswerCard(reason: reason, delay: 0.12 + Double(index) * 0.05) {
                        Haptics.shared.tap()
                        step = .answer(reason)
                    }
                }
            }
        }
    }

    private func sheetTitle(_ title: String) -> some View {
        Text(title).font(.rounded(.title2, .bold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }

    private func sheetLine(_ line: String) -> some View {
        Text(line).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Its answer

    private func advice(_ reason: UrgeReason) -> some View {
        let words = reason == .needed ? UrgeReason.cannotOpen : reason.suggestion
        let content = VStack(spacing: 14) {
            IconTile(symbol: reason.symbol, color: reason.tint, size: 84).padding(.bottom, 10)
            Text(words.title).font(.rounded(.largeTitle, .bold)).revealOnAppear(delay: 0.12)
            if let line = words.line { Text(line).font(.title3).foregroundStyle(.white.opacity(0.85)).revealOnAppear(delay: 0.35) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        return VStack(spacing: 0) {
            ViewThatFits(in: .vertical) {
                content.frame(maxHeight: .infinity)
                ScrollView { content.padding(.vertical, 20) }.scrollIndicators(.hidden)
            }
            closeButton(reason).padding(.top, 10).padding(.bottom, 14)
        }
        .padding(.top, 60)
    }

    private var needed: some View {
        VStack(spacing: 14) {
            if !(largeType && writing) { sheetTitle(UrgeReason.needed.prompt) }
            ReasonCard(reason: written, writing: $writing)
            if opensCategory, !writing { sheetLine("iOS opens the whole category this app is in.").font(.footnote) }
            MinuteButtons(reason: written) { writing = false; step = .waiting($0) }
            closeButton(.needed)
        }
        .animation(.smooth(duration: 0.3), value: writing)
    }

    private func closeButton(_ reason: UrgeReason?) -> some View { BigButton(title: "Close") { turnBack(reason) } }

    private func turnBack(_ reason: UrgeReason?) {
        writing = false
        model.turnedBack(request, reason: reason, note: written.trimmed)
        reward = PauseCopy.phoneReward(for: reason)
        step = .reward
        Sounds.reward()
        Haptics.shared.success()
    }

    // MARK: "I need it"

    private var canOpen: Bool { model.canOpen(request) }
    private var opensCategory: Bool { if case .category = request.target { true } else { false } }

    private func waiting(_ minutes: Int) -> some View {
        VStack(spacing: 14) {
            whatFor
            sheetTitle("Opening in a moment")
            DrainingBar(seconds: Double(AccessPlan.waitSeconds), color: Palette.accentSolid).padding(.vertical, 18)
            closeButton(.needed)
        }
        .task {
            try? await Task.sleep(for: .seconds(AccessPlan.waitSeconds))
            guard !Task.isCancelled, step == .waiting(minutes) else { return }
            let isOpen = await model.openAccess(request, minutes: minutes, note: written.trimmed)
            guard step == .waiting(minutes) else { return }
            isOpen ? Haptics.shared.tap() : Haptics.shared.refuse()
            step = isOpen ? .open(minutes) : .failed
        }
    }

    private func open(_ minutes: Int) -> some View {
        VStack(spacing: 14) {
            sheetTitle(request.isPractice ? "That’s how it opens." : "It’s open for \(minutes) minutes.")
            if !request.isPractice { sheetLine("Go back to it now.") }
            if canOfferReminder {
                BigButton(title: "Tell me when time’s up", symbol: "bell.fill", prominent: false) {
                    Task { await model.remindWhenAccessEnds(); canOfferReminder = false }
                }
            }
            BigButton(title: "Done", action: onFinish).padding(.top, 10)
        }
        .task { canOfferReminder = request.isPractice ? false : await model.canAskForNotifications() }
    }

    private var failed: some View {
        VStack(spacing: 14) {
            sheetTitle("iOS couldn’t open it.")
            sheetLine("It’s still blocked. Give it a minute, then try again.").padding(.bottom, 10)
            BigButton(title: "Done", action: onFinish)
        }
    }

    // MARK: Turning back

    private var rewarded: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(reward.title).font(.rounded(.title, .bold)).accessibilityAddTraits(.isHeader).revealOnAppear(delay: 0.25)
            Text(reward.subtitle).font(.title3).foregroundStyle(.secondary).revealOnAppear(delay: 0.45)
            BigButton(title: "Done", action: onFinish).padding(.top, 16)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// iOS never says how wide the name is, so give it room or show the icon alone.
struct TargetLabel: View {
    let target: ReachTarget

    var body: some View {
        switch target {
        case .app(let token): Label(token)
        case .category(let token): Label(token)
        case .site(let token): Label(token)
        }
    }
}

private struct AnswerCard: View {
    let reason: UrgeReason
    let delay: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                IconTile(symbol: reason.symbol, color: reason.tint, size: 34)
                Text(reason.title).font(.rounded(.subheadline, .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 42, maxHeight: .infinity, alignment: .leading)
            .padding(12)
            .background(Palette.well, in: .rect(cornerRadius: 22, style: .continuous))
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(PressableStyle())
        .revealOnAppear(delay: delay, duration: 0.4)
    }
}

struct DrainingBar: View {
    let seconds: Double
    let color: Color
    @State private var fullness = 1.0

    var body: some View {
        Capsule().fill(color.opacity(0.2))
            .overlay(alignment: .leading) {
                GeometryReader { Capsule().fill(color).frame(width: $0.size.width * fullness) }
            }
            .frame(width: 180, height: 6)
            .onAppear { withAnimation(.linear(duration: seconds)) { fullness = 0 } }
            .accessibilityHidden(true)
    }
}
