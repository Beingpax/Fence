import SwiftUI

struct LockSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let block: FenceBlock
    @State private var height: CGFloat = 350
    @State private var lockHeight: CGFloat = 170
    @ScaledMetric(relativeTo: .largeTitle) private var big = 104

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                VStack(spacing: 4) {
                    Text(block.name).font(.rounded(.headline, .semibold)).foregroundStyle(.secondary).padding(.horizontal, 44)
                    headline
                    Text(line).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement()
                .accessibilityLabel("\(question) \(line)")
                .accessibilityAddTraits([.isHeader, .isStaticText])
                rails.padding(.vertical, 14)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22).padding(.top, 30)
            .column()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .bottom) {
            LockButton(title: "Lock", lock: {
                model.turnOn(block, with: block.lock)
                return (model.block(block.id) ?? block).lockWords(at: .now)
            }, covered: { dismiss() })
            .padding(.top, 18).padding(.bottom, 10)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { lockHeight = $0 }
        }
        .overlay(alignment: .topLeading) { RoundButton(symbol: "xmark", label: "Close") { dismiss() }.padding(16) }
        .presentationDetents([.height(height + lockHeight)])
        .presentationBackground(Palette.card)
    }

    @ViewBuilder private var headline: some View {
        if let words = block.lock.method == .place ? block.schedule.place?.name : end?.formatted(date: .omitted, time: .shortened), !words.isEmpty {
            Text(words).font(.system(size: big, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.3)
        } else {
            Image(systemName: block.lock.method.symbol).font(.system(size: min(big, 120) * 0.8, weight: .semibold)).frame(minHeight: 116)
        }
    }

    private var end: Date? { block.lockDeadline(from: model.now) }

    private var line: String {
        switch block.lock.method {
        case .typing, .none: return "To switch it off, you’ll type a long code."
        case .place: return "While you’re there, no way to switch it off."
        case .duration, .untilTime:
            guard let end, !Calendar.current.isDate(end, inSameDayAs: model.now) else { return "Until then, no way to switch it off." }
            return "That’s \(day(end)). Until then, no way to switch it off."
        }
    }

    private func day(_ date: Date) -> String {
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: model.now), Calendar.current.isDate(date, inSameDayAs: tomorrow) { return "tomorrow" }
        return "on \(date.formatted(date.timeIntervalSince(model.now) < 6 * 86_400 ? .dateTime.weekday(.wide) : .dateTime.month(.wide).day()))"
    }

    private var question: String {
        if block.lock.method == .place, let place = block.schedule.place { return "Lock “\(block.name)” at \(place.title)?" }
        if let end { return "Lock “\(block.name)” until \(FenceBlock.clock(end, from: model.now))?" }
        return "Lock “\(block.name)” with a code?"
    }

    @ViewBuilder private var rails: some View {
        let held = Guardrail.allCases.filter(model.state.guardrails.contains)
        if !held.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                ForEach(held) { rail in
                    VStack(spacing: 8) {
                        Image(systemName: rail.symbol).font(.title2).foregroundStyle(Palette.accent).frame(height: 30)
                        Text(rail.short).font(.footnote.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel(rail.promise)
                    .accessibilityAddTraits(.isStaticText)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
}

struct UnlockSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @Environment(\.dismiss) private var dismiss
    let block: FenceBlock

    var body: some View {
        if block.lock.isTimeLocked(at: model.now) || block.lock.method == .place { waiting } else { CodeEntry(block: block) }
    }

    private var waiting: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottom) {
                LandscapePhoto(landscape: Landscape(at: model.now))
                LumiAtFence(mood: .idle, light: Landscape(at: model.now).light.onWhite).offset(y: 24)
            }
            .frame(height: 210)
            .clipShape(.rect(cornerRadius: 28, style: .continuous))
            Text("“\(block.name)” is locked").font(.rounded(.title2, .bold))
            if let end = block.lock.engagedUntil {
                Text("You can switch it off \(Calendar.current.isDate(end, inSameDayAs: model.now) ? "at " : "")\(FenceBlock.clock(end, from: model.now)).").foregroundStyle(.secondary)
                Text(end, style: .relative).font(.rounded(.title, .semibold)).monospacedDigit().padding(.vertical, 4)
            } else if let place = block.schedule.place {
                Text(model.canSeePlaces ? "It lets go when you leave \(place.title)." : "Fence can’t see where you are, so it stays locked until Location is on again.").foregroundStyle(.secondary)
                if !model.canSeePlaces, let settings = URL(string: UIApplication.openSettingsURLString) { Link("Open Settings", destination: settings) }
            }
            Spacer(minLength: 0)
            BigButton(title: "OK") { dismiss() }
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .presentationDetents(largeType ? [.large] : [.height(500)])
        .presentationBackground(Palette.card)
    }
}

private struct CodeEntry: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let block: FenceBlock
    @State private var code: [Character]
    @State private var typed = ""
    @ScaledMetric(relativeTo: .largeTitle) private var big = 92

    private static let size = 4

    init(block: FenceBlock) {
        self.block = block
        _code = State(initialValue: Array(UnlockCode.make()))
    }

    private var isRight: Bool { Array(typed) == code }
    private var wrong: Int? { zip(typed, code).enumerated().first { $0.element.0 != $0.element.1 }?.offset }
    private var groups: Int { (code.count + Self.size - 1) / Self.size }
    private var group: Int { min((wrong ?? typed.count) / Self.size, groups - 1) }

    var body: some View {
        VStack(spacing: 0) {
            Text(isRight ? "That’s the whole code." : wrong != nil ? "That letter’s wrong. Delete it and carry on." : "Type this to switch off \(block.name)")
                .font(.body.weight(.medium))
                .foregroundStyle(wrong != nil ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .padding(.top, 40)
            Spacer(minLength: 12)
            ZStack {
                if isRight { Image(systemName: "lock.open.fill").font(.system(size: min(big, 120) * 0.8, weight: .semibold)).foregroundStyle(Palette.accent).transition(turning) }
                else { letters.id(group).transition(turning) }
            }
            .frame(maxWidth: .infinity, minHeight: 130)
            // Stays put as the letters change, so the keyboard never drops.
            .overlay { TypingField(text: $typed, limit: wrong.map { $0 + 1 } ?? code.count) }
            HStack(spacing: 8) {
                ForEach(0..<groups, id: \.self) { index in
                    Capsule().fill(isRight || index < group ? AnyShapeStyle(Palette.accentSolid) : AnyShapeStyle(Color(uiColor: .systemFill))).frame(maxWidth: 30).frame(height: 7)
                }
            }
            .padding(.top, 18)
            .accessibilityHidden(true)
            Spacer(minLength: 20)
            if isRight {
                BigButton(title: "Switch off") { model.unlockedWithCode(block.id); dismiss() }
                QuietButton(title: "Keep it on") { dismiss() }
            } else {
                BigButton(title: "Keep it on") { dismiss() }
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22).padding(.bottom, 12)
        .column()
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.3), value: group)
        .animation(.smooth(duration: 0.3), value: isRight)
        .onChange(of: wrong) { _, wrong in if wrong != nil { Haptics.shared.refuse() } }
        .onChange(of: group) { Haptics.shared.tap() }
        .presentationDetents([.large])
        .presentationBackground(Palette.page)
    }

    private var turning: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .offset(x: 50).combined(with: .opacity), removal: .offset(x: -50).combined(with: .opacity))
    }

    private var letters: some View {
        let entered = Array(typed), start = group * Self.size, shown = start..<min(start + Self.size, code.count)
        return HStack(spacing: 2) {
            ForEach(shown, id: \.self) { index in
                Text(String(code[index])).foregroundStyle(index == wrong ? AnyShapeStyle(.red) : index < min(entered.count, wrong ?? .max) ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary.opacity(0.75)))
            }
        }
        .font(.system(size: big, weight: .bold, design: .monospaced))
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .accessibilityElement()
        .accessibilityLabel("Code: \(shown.map { String(code[$0]) }.joined(separator: " "))")
        .accessibilityValue("Part \(group + 1) of \(groups)")
    }
}
