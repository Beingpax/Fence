import ActivityKit
import Foundation

struct AccessActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var start: Date
        var end: Date
        var note: String
        var isBlockedAfter = true
    }
}
