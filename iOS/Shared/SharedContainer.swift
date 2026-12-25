import Foundation
import os

/// Each file has one writer, so nothing races.
enum Shared {
    static let group = "group.com.prakashjoshipax.Fence"
    static let log = Logger(subsystem: "com.prakashjoshipax.Fence.ios", category: "Fence")

    static let directory: URL = {
        let real = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) ?? .applicationSupportDirectory
        guard isTrial else { return real }
        let trial = real.appending(path: "Trial", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: trial, withIntermediateDirectories: true)
        return trial
    }()

    static var defaults: UserDefaults { UserDefaults(suiteName: isTrial ? group + ".trial" : group) ?? .standard }

    /// Tests and previews keep their own files, and hold nothing on the device.
    static let isTrial: Bool = {
        #if DEBUG
        ["debugSeed", "debugReset", "debugAuthorized"].contains { UserDefaults.standard.object(forKey: $0) != nil }
        #else
        false
        #endif
    }()

    static func url(_ name: String) -> URL { directory.appending(path: name) }
    static func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: url(name).path(percentEncoded: false)) }

    static func read<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            log.error("Couldn't read \(name, privacy: .public): \(error, privacy: .public)")
            return nil
        }
    }

    @discardableResult
    static func write<T: Encodable>(_ value: T, to name: String) -> Bool {
        do {
            // Readable after the first unlock: timers fire while the phone is locked again.
            try JSONEncoder().encode(value).write(to: url(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            log.error("Couldn't write \(name, privacy: .public): \(error, privacy: .public)")
            return false
        }
    }

    static func remove(_ name: String) { try? FileManager.default.removeItem(at: url(name)) }
}

enum Preference {
    static let notificationsKey = "notifications"
    static let soundsKey = "sounds"
    static let hapticsKey = "haptics"
    static let onboardedKey = "hasOnboarded.v1"
    static let accessKey = "hasAccess"

    static func isOn(_ key: String) -> Bool { Shared.defaults.object(forKey: key) as? Bool ?? true }
}
