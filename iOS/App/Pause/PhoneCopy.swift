import UIKit

extension UrgeReason {
    @MainActor var suggestion: (title: String, line: String?) {
        switch self {
        case .habit: ("That was automatic.", "Pick up where you left off.")
        case .checking: ("It can wait.", "Pick one time to check it all.")
        case .waiting: ("It won’t be quick.", "Stretch, or plan what’s next.")
        case .rest: ("Take a real break.", "Put the \(Device.name) down for a few minutes.")
        case .avoiding: ("Start small.", "Do one step that takes two minutes.")
        case .needed: (prompt, nil)
        }
    }
}

extension UrgeReason {
    static let cannotOpen: (title: String, line: String?) = ("Fence can’t open this one.", "Only certain apps are allowed right now, and iOS doesn’t say which app this is.")
}

extension PauseCopy {
    @MainActor
    static func phoneReward(for reason: UrgeReason?) -> Reward {
        guard let reason, let lines = turnedBack[reason] else { return reward(for: reason) }
        return CopyDeck.draw(lines.filter { !forADesk.contains($0.title) }, deck: "reward.\(reason.rawValue).phone")
    }

    /// Written for someone sitting at a Mac, and not always true with a phone in hand.
    static let forADesk: Set<String> = ["Leave your phone too.", "Stand up for a bit.", "Check on what you’re waiting for."]
}

@MainActor
enum Device {
    static let name = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "phone"
}
