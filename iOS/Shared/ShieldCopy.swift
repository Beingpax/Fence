enum ShieldCopy {
    static func make(name given: String?, visits: Int, afterAccess: Bool = false) -> (title: String, subtitle: String) {
        if afterAccess { return (given.map { "Time’s up on \($0)." } ?? "Time’s up.", "It’s blocked again. Close it, or take a breath in Fence first.") }
        let name = given ?? "This"
        return switch visits {
        case 0: ("\(name) is blocked right now.", "Close it and carry on. If you want to open it, take a breath in Fence first.")
        case 1: ("\(name) again?", "No problem. Close it, or take a breath in Fence first.")
        default: ("\(name) keeps coming up.", "That’s okay. Close it, or take a breath in Fence first.")
        }
    }
}
