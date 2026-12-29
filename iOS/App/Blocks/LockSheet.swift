import SwiftUI

/// What switching a block on would lock, or locking by hand.
struct LockSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let what: Lockable
    @State private var lock: FenceLock
    @State private var isShut = false
    @State private var pull: CGFloat = 0
    @State private var height: CGFloat = 510
    @State private var lockHeight: CGFloat = 96

    init(_ what: Lockable, lock: FenceLock) {
        self.what = what
        _lock = State(initialValue: lock)
    }

    private struct Plan {
        var name: String
        var hold: Hold?
        var block: FenceBlock?
    }

    private var plan: Plan {
        guard let block = what.block else { return Plan(name: "Fence", hold: Hold(end: .at(lock.deadline(from: model.now)), wayOut: lock.wayOut)) }
        let (on, hold) = model.turningOn(block)
        return Plan(name: block.name, hold: hold, block: on)
    }

    var body: some View {
        let plan = plan
        ScrollView {
            VStack(spacing: 10) {
                VStack(spacing: 0) {
                    Text(plan.name).font(.rounded(.headline, .semibold)).foregroundStyle(.secondary).padding(.horizontal, 44)
                    Padlock(face: face(plan), pull: $pull, isShut: isShut)
                    Text(line(plan)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 26)
                }
                .accessibilityElement()
                .accessibilityLabel("\(question(plan)) \(line(plan))")
                .accessibilityAddTraits([.isHeader, .isStaticText])
                if plan.block == nil { length.padding(.top, 14) }
                rails.padding(.vertical, 14)
            }
            .allowsHitTesting(!isShut)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22).padding(.top, 30)
            .column()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .bottom) {
            SlideToLock(title: "Lock", pull: $pull, lock: shut) { dismiss() }
                .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 10)
                .column()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { lockHeight = $0 }
        }
        .overlay(alignment: .topLeading) { RoundButton(symbol: "xmark", label: "Close") { dismiss() }.padding(16) }
        .presentationDetents([.height(height + lockHeight)])
        .presentationBackground(Palette.card)
    }

    private func shut() -> LockWords {
        isShut = true
        guard let block = what.block else {
            model.lockByHand(lock)
            return LockWords(hold: model.state.lock.hold(at: .now), at: .now)
        }
        model.turnOn(block.id)
        let on = model.block(block.id) ?? block
        return LockWords(hold: model.hold(on: on), block: on, at: .now)
    }

    private var length: some View {
        VStack(spacing: 10) {
            Picker("How long", selection: $lock.length) {
                Text("For a while").tag(FenceLock.Length.duration)
                Text("Until a time").tag(FenceLock.Length.untilTime)
            }
            .pickerStyle(.segmented)
            if lock.length == .untilTime {
                SettingLine(title: "Locked until") {
                    DatePicker("Locked until", selection: Binding(get: { lock.untilTime.date(on: .now) }, set: { lock.untilTime = TimeOfDay(date: $0) }), displayedComponents: .hourAndMinute).labelsHidden()
                }
            } else {
                SettingLine(title: "Locked for") {
                    Picker("Locked for", selection: $lock.duration) { ForEach(FenceLock.durations, id: \.self) { Text(FenceLock.name($0)).tag($0) } }
                }
            }
        }
    }

    private func face(_ plan: Plan) -> Padlock.Face? {
        let next = plan.hold == nil ? plan.block?.nextStart(after: model.now) : nil
        if let place = plan.hold?.place ?? (plan.hold == nil && next == nil ? plan.block?.schedule.place : nil) { return Padlock.Face(label: "At", words: place.title) }
        return (next ?? plan.hold?.until).map { Padlock.Face(label: next == nil ? "Until" : "From", words: $0.formatted(date: .omitted, time: .shortened)) }
    }

    private func line(_ plan: Plan) -> String {
        guard let hold = plan.hold else {
            let after = model.state.lock.wayOut == .code ? "After that, switching it off takes a long code." : "After that, no way to switch it off until it ends."
            return (plan.block?.locksWhen(from: model.now).map { "It locks \($0). " } ?? "") + after
        }
        let code = plan.block == nil ? "opening it takes a long code." : "switching it off takes a long code."
        let none = plan.block == nil ? "nothing can be switched off." : "no way to switch it off."
        switch hold.end {
        case .at(let end):
            let day = Calendar.current.isDate(end, inSameDayAs: model.now) ? "" : "That’s \(day(end)). "
            return day + "Until then, " + (hold.takesCode ? code : none)
        case .leaving: return "While you’re there, " + (hold.takesCode ? code : none)
        case .later: return "Until it ends, " + (hold.takesCode ? code : none)
        case nil: return "To switch it off, you’ll type a long code."
        }
    }

    private func day(_ date: Date) -> String {
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: model.now), Calendar.current.isDate(date, inSameDayAs: tomorrow) { return "tomorrow" }
        return "on \(date.formatted(date.timeIntervalSince(model.now) < 6 * 86_400 ? .dateTime.weekday(.wide) : .dateTime.month(.wide).day()))"
    }

    private func question(_ plan: Plan) -> String {
        let name = plan.block == nil ? plan.name : "“\(plan.name)”"
        guard let hold = plan.hold else { return "Switch on \(name)?" }
        return switch hold.end {
        case .at(let end): "Lock \(name) until \(FenceBlock.clock(end, from: model.now))?"
        case .leaving(let place): "Lock \(name) at \(place.title)?"
        case .later: "Lock \(name)?"
        case nil: "Lock \(name) with a code?"
        }
    }

    @ViewBuilder private var rails: some View {
        // Installing nothing hides the App Store as well, and five don't fit.
        let on = model.state.guardrails, held = Guardrail.allCases.filter { on.contains($0) && !($0 == .noAppStore && on.contains(.noNewApps)) }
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

extension FenceLock {
    static func name(_ duration: TimeInterval) -> String {
        let units: Set<Duration.UnitsFormatStyle.Unit> = duration >= 86_400 ? [.days] : [.hours, .minutes]
        return Duration.seconds(duration).formatted(.units(allowed: units, width: .wide))
    }
}

struct UnlockSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @Environment(\.dismiss) private var dismiss
    let what: Lockable
    /// As it was when this opened, so the page never changes under someone typing.
    @State private var hold: Hold?

    init(_ what: Lockable, hold: Hold?) {
        self.what = what
        _hold = State(initialValue: hold)
    }

    var body: some View {
        if let block = what.block, let hold, !hold.takesCode { waiting(block, hold) } else { CodeEntry(what: what) }
    }

    private func waiting(_ block: FenceBlock, _ hold: Hold) -> some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottom) {
                LandscapePhoto(landscape: Landscape(at: model.now))
                LumiAtFence(mood: .idle, light: Landscape(at: model.now).light.onWhite).offset(y: 24)
            }
            .frame(height: 210)
            .clipShape(.rect(cornerRadius: 28, style: .continuous))
            Text("“\(block.name)” is locked").font(.rounded(.title2, .bold))
            if let end = hold.until {
                Text("You can switch it off \(FenceBlock.clockAt(end, from: model.now)).").foregroundStyle(.secondary)
                Text(end, style: .relative).font(.rounded(.title, .semibold)).monospacedDigit().padding(.vertical, 4)
            } else if let place = hold.place {
                Text(model.canSeePlaces ? "It lets go when you leave \(place.title)." : "Fence can’t see where you are, so it stays locked until Location is on again.").foregroundStyle(.secondary)
                if !model.canSeePlaces, let settings = URL(string: UIApplication.openSettingsURLString) { Link("Open Settings", destination: settings) }
            } else {
                Text("You can switch it off when it’s over.").foregroundStyle(.secondary)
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
    let what: Lockable
    @State private var code: [Character]
    @State private var typed = ""
    @ScaledMetric(relativeTo: .largeTitle) private var big = 92

    private static let size = 4

    init(what: Lockable) {
        self.what = what
        _code = State(initialValue: Array(UnlockCode.make()))
    }

    private var isRight: Bool { Array(typed) == code }
    private var wrong: Int? { zip(typed, code).enumerated().first { $0.element.0 != $0.element.1 }?.offset }
    private var groups: Int { (code.count + Self.size - 1) / Self.size }
    private var group: Int { min((wrong ?? typed.count) / Self.size, groups - 1) }

    var body: some View {
        VStack(spacing: 0) {
            Text(isRight ? "That’s the whole code." : wrong != nil ? "That letter’s wrong. Delete it and carry on." : "Type this to \(what.block.map { "switch off \($0.name)" } ?? "unlock Fence")")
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
                BigButton(title: action) { model.unlockedWithCode(what); dismiss() }
                QuietButton(title: keep) { dismiss() }
            } else {
                BigButton(title: keep) { dismiss() }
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

    private var keep: String { what.block == nil ? "Keep it locked" : "Keep it on" }
    private var action: String {
        guard what.block == nil else { return "Switch off" }
        return model.state.lock.when == .byHand ? "Unlock" : "Unlock for \(Int(FenceLock.openTime / 60)) minutes"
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
