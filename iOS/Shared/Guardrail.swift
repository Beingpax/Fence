import Foundation

enum Guardrail: String, Codable, CaseIterable, Identifiable, Sendable {
    case keepApps, noNewApps, clock, purchases

    static let defaults: Set<Guardrail> = [.keepApps, .noNewApps, .clock]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keepApps: "No deleting apps"
        case .noNewApps: "No installing apps"
        case .clock: "No changing the clock"
        case .purchases: "No in-app purchases"
        }
    }

    var short: String {
        switch self {
        case .keepApps: "No deleting"
        case .noNewApps: "No installing"
        case .clock: "No clock changes"
        case .purchases: "No purchases"
        }
    }

    var detail: String {
        switch self {
        case .keepApps: "Nothing can be deleted, Fence included."
        case .noNewApps: "Nothing new from the App Store."
        case .clock: "Setting the time forward won’t end a lock."
        case .purchases: "Games and apps can’t sell you anything."
        }
    }

    var promise: String {
        switch self {
        case .keepApps: "You can’t delete any app, Fence included."
        case .noNewApps: "You can’t install new apps."
        case .clock: "You can’t change the clock."
        case .purchases: "You can’t buy anything inside apps."
        }
    }

    var symbol: String {
        switch self {
        case .keepApps: "trash.slash.fill"
        case .noNewApps: "square.and.arrow.down.badge.xmark.fill"
        case .clock: "clock.badge.checkmark.fill"
        case .purchases: "cart.fill"
        }
    }
}
