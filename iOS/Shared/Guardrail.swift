import Foundation

enum Guardrail: String, Codable, CaseIterable, Identifiable, Sendable {
    case keepApps, noAppStore, noNewApps, clock, purchases

    /// Not `noNewApps`: it can stop Xcode and updates too, for as long as a lock lasts.
    static let defaults: Set<Guardrail> = [.keepApps, .noAppStore, .clock]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keepApps: "No deleting apps"
        case .noAppStore: "No App Store"
        case .noNewApps: "No installing apps"
        case .clock: "No changing the clock"
        case .purchases: "No in-app purchases"
        }
    }

    var short: String {
        switch self {
        case .keepApps: "No deleting"
        case .noAppStore: "No App Store"
        case .noNewApps: "No installing"
        case .clock: "No clock changes"
        case .purchases: "No purchases"
        }
    }

    var detail: String {
        switch self {
        case .keepApps: "Nothing can be deleted, Fence included."
        case .noAppStore: "The App Store is hidden."
        case .noNewApps: "Nothing can be installed, from anywhere."
        case .clock: "Setting the time forward won’t end a lock."
        case .purchases: "Games and apps can’t sell you anything."
        }
    }

    var promise: String {
        switch self {
        case .keepApps: "You can’t delete any app, Fence included."
        case .noAppStore: "The App Store is hidden."
        case .noNewApps: "You can’t install any app, from anywhere."
        case .clock: "You can’t change the clock."
        case .purchases: "You can’t buy anything inside apps."
        }
    }

    var symbol: String {
        switch self {
        case .keepApps: "trash.slash.fill"
        case .noAppStore: "storefront.fill"
        case .noNewApps: "square.and.arrow.down.badge.xmark.fill"
        case .clock: "clock.badge.checkmark.fill"
        case .purchases: "cart.fill"
        }
    }
}

extension Set<Guardrail> {
    /// "No deleting, no App Store, no clock changes".
    var summary: String {
        let on = Guardrail.allCases.filter(contains).map(\.short)
        guard let first = on.first else { return "Nothing else" }
        return ([first] + on.dropFirst().map { $0.prefix(1).lowercased() + $0.dropFirst() }).joined(separator: ", ")
    }
}
