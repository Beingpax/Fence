import Foundation

/// Who peeks over the cards. Picked in Settings and read by everything that shows it: the app
/// and its helper on the Mac, the app and its shield on the iPhone.
enum MascotCharacter: String, CaseIterable, Identifiable, Sendable {
    case lumi, sunflower

    static let storageKey = "Fence.mascot"

    /// Where the choice is kept. One instance: views on another one don't hear of a change.
    /// Unsafe only to the compiler: `UserDefaults` is thread-safe.
    nonisolated(unsafe) static let store: UserDefaults = {
        #if os(iOS)
        return Shared.defaults
        #else
        return .standard
        #endif
    }()

    static var current: MascotCharacter {
        store.string(forKey: storageKey).flatMap(MascotCharacter.init(rawValue:)) ?? .lumi
    }

    var id: Self { self }

    var name: String {
        switch self {
        case .lumi: "Lumi"
        case .sunflower: "Sunflower"
        }
    }

    /// How its picture files start.
    var filePrefix: String {
        switch self {
        case .lumi: "Lumi"
        case .sunflower: "Sunflower"
        }
    }
}

/// The mascot people picked, by the name onboarding and Settings use for it.
enum Mascot {
    static var name: String { MascotCharacter.current.name }
}
