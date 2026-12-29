import Foundation

extension LockWords {
    init(hold: Hold?, block: FenceBlock? = nil, at now: Date) {
        guard let hold else {
            let when = block?.locksWhen(from: now)
            self.init(when.map { "It locks \($0)" } ?? "It’s on", symbol: when == nil ? "checkmark" : block?.nextStart(after: now) == nil ? "location.fill" : "clock.fill")
            return
        }
        switch hold.end {
        case .at(let end): self.init("Locked until \(FenceBlock.clock(end, from: now))")
        case .leaving(let place): self.init("Locked until you leave \(place.title)")
        case .later: self.init("Locked until it ends")
        case nil: self.init("Locked until you type the code")
        }
    }
}
