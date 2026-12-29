#if DEBUG
import Foundation
import ManagedSettings

/// Launch arguments for trying screens in debug builds, with files of their own that block nothing:
/// `-debugSeed demo|locked|code|off|many|place|empty`, `-debugReset YES`, `-debugAuthorized YES|NO`, `-debugBlind YES`,
/// `-debugTab journal`, `-debugSheet lock|hand|unlock|code|protect|edit|new|settings`, `-debugPage 0…5`, `-debugOpen YES`,
/// `-debugPause YES|real`, `-debugPauseAfter 5`, `-debugPlace snowy-ridge`, `-debugLight morning`, `-debugMascot sunflower`,
/// `-debugStep question|habit|needed|waiting|open|failed|reward|when|hours|place`.
@MainActor
enum DebugLaunch {
    static let looksAuthorized = UserDefaults.standard.object(forKey: "debugAuthorized") == nil ? nil : UserDefaults.standard.bool(forKey: "debugAuthorized")
    static let looksBlind = UserDefaults.standard.bool(forKey: "debugBlind")
    static let step = UserDefaults.standard.string(forKey: "debugStep")

    static func edited(in model: AppModel) -> FenceBlock? {
        switch UserDefaults.standard.string(forKey: "debugSheet") { case "edit": model.state.blocks.first; case "new": FenceBlock(); default: nil }
    }
    static var pauseStep: PauseView.Step? {
        switch step {
        case "question": .question
        case "waiting": .waiting(2)
        case "open": .open(2)
        case "failed": .failed
        case "reward": .reward
        default: step.flatMap(UrgeReason.init).map(PauseView.Step.answer)
        }
    }

    static func prepare() {
        let arguments = UserDefaults.standard
        if arguments.bool(forKey: "debugReset") {
            for file in [FenceState.file, FenceState.backup, AccessGrant.file, Journal.file, ShownShield.file, PendingReach.file] { Shared.remove(file) }
            Shared.defaults.removeObject(forKey: Preference.onboardedKey)
        }
        guard let seed = arguments.string(forKey: "debugSeed") else { return }
        Shared.defaults.set(true, forKey: Preference.onboardedKey)
        Shared.defaults.set(arguments.string(forKey: "debugMascot"), forKey: MascotCharacter.storageKey)
        state(seed).save()
        Shared.remove(Journal.file)
        Shared.remove(AccessGrant.file)
        if arguments.bool(forKey: "debugOpen"), let site = try? JSONDecoder().decode(WebDomainToken.self, from: Data(#"{"data":"AAAA"}"#.utf8)) {
            AccessGrant.save([AccessGrant(target: .site(site), start: .now, end: .now.addingTimeInterval(290))])
        }
        if seed != "empty" { journal().forEach(Journal.append) }
    }

    static func open(_ model: AppModel) {
        let arguments = UserDefaults.standard
        if let tab = arguments.string(forKey: "debugTab").flatMap(AppTab.init) { model.tab = tab }
        switch arguments.string(forKey: "debugSheet") {
        case "lock": model.locking = model.state.blocks.last.map(Lockable.block)
        case "hand": model.locking = .fence
        case "unlock": model.unlocking = model.state.blocks.first.map(Lockable.block)
        case "code": model.unlocking = model.state.blocks.last.map(Lockable.block)
        default: break
        }
        if let kind = arguments.string(forKey: "debugPause") { model.present(PauseRequest(isPractice: kind != "real")) }
        let delay = arguments.double(forKey: "debugPauseAfter")
        if delay > 0 { Task { try? await Task.sleep(for: .seconds(delay)); model.pause = PauseRequest(isPractice: true) } }
    }

    private static func state(_ seed: String) -> FenceState {
        var state = FenceState()
        guard seed != "empty" else { return state }
        var feeds = FenceBlock(name: "Distractions", symbol: "hand.raised.fill", tint: .indigo, sites: ["instagram.com", "youtube.com", "x.com"])
        feeds.switchOn(at: .now)
        var evenings = FenceBlock(name: "Evenings", symbol: "moon.stars.fill", tint: .purple, sites: ["example.com"],
                                  schedule: .windows([ScheduleWindow(days: Set(Weekday.allCases), start: TimeOfDay(hour: 21), end: TimeOfDay(hour: 7))]))
        evenings.switchOn(at: .now)
        let deep = FenceBlock(name: "Deep work", symbol: "brain.head.profile", tint: .teal, sites: ["example.org"], schedule: .timer(minutes: 50))
        state.blocks = [feeds, evenings, deep]
        // By hand and not locked, unless it's asked for.
        state.lock.when = seed == "code" ? .withBlocks : .byHand
        if seed == "locked" { (state.lock.wayOut, state.lock.engagedUntil) = (.waiting, state.lock.deadline(from: .now)) }
        switch seed {
        case "off": for index in state.blocks.indices { state.blocks[index].isOn = false }
        case "many": state.blocks += ["Shopping", "Games with the long name", "News"].map { FenceBlock(name: $0, symbol: "cart.fill", tint: .orange, sites: ["example.net"]) }
        case "place":
            var gym = FenceBlock(name: "Gym", symbol: "dumbbell.fill", tint: .orange, sites: ["example.net"], schedule: .place(Place(name: "the gym", latitude: 0, longitude: 0)))
            gym.switchOn(at: .now)
            state.blocks = [gym]
        default: break
        }
        return state
    }

    private static func journal() -> [JournalEntry] {
        let hours = [8, 9, 9, 11, 13, 13, 13, 16, 18, 21, 22]
        return (0..<16).flatMap { day in
            hours.enumerated().compactMap { index, hour -> JournalEntry? in
                guard (index * 7 + day * day * 5) % (2 + day % 5) != 0, let date = Calendar.current.date(byAdding: .day, value: -day, to: .now),
                      let time = Calendar.current.date(bySettingHour: hour, minute: index * 5, second: 0, of: date), time < .now else { return nil }
                let reason = UrgeReason.allCases[(index + day) % UrgeReason.allCases.count]
                return JournalEntry(date: time, outcome: reason == .needed ? .access : .turnedBack, reason: reason.rawValue,
                                    note: reason == .needed ? "Mum sent the address for dinner and I need to send her the train times before she leaves the house at six." : nil)
            }
        }
    }
}
#endif
