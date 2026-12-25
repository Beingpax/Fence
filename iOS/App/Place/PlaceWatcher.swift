import CoreLocation
import Observation
import UIKit

/// Uses two of iOS's location services, so one missing a change isn't the end of it.
@MainActor
@Observable
final class PlaceWatcher: NSObject, CLLocationManagerDelegate {
    static let shared = PlaceWatcher()

    enum Access { case ready, notAsked, notAlways, notPrecise, off }

    private(set) var access = Access.notAsked
    var canLook: Bool { Shared.isTrial || (access != .notAsked && access != .off) }

    var canAsk: Bool { access == .notAsked || (access == .notAlways && !hasAskedForAlways) }
    private var hasAskedForAlways = Shared.defaults.bool(forKey: askedKey) { didSet { Shared.defaults.set(hasAskedForAlways, forKey: Self.askedKey) } }

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var session: CLServiceSession?
    @ObservationIgnored private var monitor: CLMonitor?
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var updating: Task<Void, Never>?
    @ObservationIgnored private var checking: Task<Void, Never>?
    @ObservationIgnored private var followed: [String: Place] = [:]

    private static let monitorName = "places"
    private static let followingKey = "followsPlaces"
    private static let askedKey = "askedForAlways"

    private override init() {
        super.init()
        manager.delegate = self
        access = Self.access(of: manager)
        if access == .notAsked { hasAskedForAlways = false }
    }

    // MARK: Permission

    private static func access(of manager: CLLocationManager) -> Access {
        switch manager.authorizationStatus {
        case .notDetermined: .notAsked
        case .authorizedAlways: manager.accuracyAuthorization == .fullAccuracy ? .ready : .notPrecise
        case .authorizedWhenInUse: .notAlways
        default: .off
        }
    }

    static func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    func askToLook() async {
        guard !Shared.isTrial, manager.authorizationStatus == .notDetermined else { return }
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        do {
            for try await answer in session.diagnostics where !answer.authorizationRequestInProgress { break }
        } catch { Shared.log.error("Couldn't ask for location: \(error, privacy: .public)") }
        accessMayHaveChanged()
    }

    /// Doesn't wait for "Always": iOS never tells an app about a no.
    func ask() async {
        await askToLook()
        guard !Shared.isTrial, manager.authorizationStatus == .authorizedWhenInUse, !hasAskedForAlways else { return }
        hasAskedForAlways = true
        manager.requestAlwaysAuthorization()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { accessMayHaveChanged() }
    }

    private func accessMayHaveChanged() {
        let next = Self.access(of: manager)
        guard next != access else { return }
        access = next
        if next == .notAsked { hasAskedForAlways = false }
        followed = [:]
        AppModel.shared.placeAccessChanged()
    }

    // MARK: Watching

    func follow(_ blocks: [FenceBlock]) {
        guard !Shared.isTrial else { return }
        let places = access == .ready
            ? Dictionary(uniqueKeysWithValues: blocks.compactMap { block in block.isOn ? block.schedule.place.map { (block.id.uuidString, $0) } : nil })
            : [:]
        guard places != followed || (monitor == nil && Shared.defaults.bool(forKey: Self.followingKey)) else { return }
        followed = places
        if places.isEmpty {
            session?.invalidate()
            session = nil
            manager.stopMonitoringSignificantLocationChanges()
        } else if session == nil {
            session = CLServiceSession(authorization: .always)
            manager.startMonitoringSignificantLocationChanges()
        }
        // One at a time, in order: two at once could undo each other.
        updating = Task { [previous = updating] in
            await previous?.value
            await update(to: places)
        }
        look()
    }

    private func update(to places: [String: Place]) async {
        let monitor = await opened()
        for id in await monitor.identifiers where places[id] == nil { await monitor.remove(id) }
        for (id, place) in places {
            let record = await monitor.record(for: id)
            if let known = record?.condition as? CLMonitor.CircularGeographicCondition, known.matches(place) {
                if let event = record?.lastEvent { took(event) }
            } else {
                await monitor.add(place.condition, identifier: id)
            }
        }
        Shared.defaults.set(!places.isEmpty, forKey: Self.followingKey)
        Shared.log.info("Following \(places.count) places")
    }

    /// iOS allows one monitor per name, so it's opened once and kept.
    private func opened() async -> CLMonitor {
        if let monitor { return monitor }
        let monitor = await CLMonitor(Self.monitorName)
        self.monitor = monitor
        let events = await monitor.events
        listening = Task {
            do {
                for try await event in events { took(event) }
            } catch {
                Shared.log.error("Stopped following places: \(error, privacy: .public)")
            }
        }
        return monitor
    }

    private func took(_ event: CLMonitor.Event) {
        if event.conditionUnsupported || event.conditionLimitExceeded { Shared.log.error("iOS isn't watching a place") }
        guard let id = UUID(uuidString: event.identifier), followed[event.identifier] != nil else { return }
        switch event.state {
        case .satisfied: AppModel.shared.placed(id, isThere: true)
        case .unsatisfied: AppModel.shared.placed(id, isThere: false)
        // Not knowing changes nothing: what's held stays held.
        default: break
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            guard let here = locations.last else { return }
            if here.isSharp { Task { await judge(here) } } else { look() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        Shared.log.error("No word on location: \(error, privacy: .public)")
    }

    func look() {
        guard access == .ready, !followed.isEmpty, checking == nil else { return }
        let time = UIApplication.shared.beginBackgroundTask()
        checking = Task {
            defer { checking = nil; UIApplication.shared.endBackgroundTask(time) }
            if let here = await Self.here() { await judge(here) }
        }
    }

    private func judge(_ here: CLLocation) async {
        for (key, place) in followed {
            guard let id = UUID(uuidString: key), let isThere = place.contains(here), AppModel.shared.placed(id, isThere: isThere) else { continue }
            await monitor?.add(place.condition, identifier: key, assuming: isThere ? .satisfied : .unsatisfied)
        }
    }

    static func here() async -> CLLocation? {
        #if DEBUG
        if Shared.isTrial { return CLLocation(latitude: 52.5163, longitude: 13.3777) }
        #endif
        // Without a session of its own, iOS would bring up its question by itself.
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        return await withTaskGroup(of: CLLocation?.self) { group in
            group.addTask {
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let location = update.location, location.isSharp { return location }
                    }
                } catch { Shared.log.error("No location: \(error, privacy: .public)") }
                return nil
            }
            group.addTask { try? await Task.sleep(for: .seconds(10)); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}

extension Place {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    var condition: CLMonitor.CircularGeographicCondition { .init(center: coordinate, radius: radius) }

    func contains(_ location: CLLocation) -> Bool? {
        let distance = location.distance(from: CLLocation(latitude: latitude, longitude: longitude))
        if distance <= radius { return true }
        return distance - location.horizontalAccuracy > radius ? false : nil
    }
}

private extension CLMonitor.CircularGeographicCondition {
    func matches(_ place: Place) -> Bool {
        abs(center.latitude - place.latitude) < 1e-6 && abs(center.longitude - place.longitude) < 1e-6 && abs(radius - place.radius) < 1
    }
}

private extension CLLocation {
    var isSharp: Bool { horizontalAccuracy >= 0 && horizontalAccuracy < 150 && abs(timestamp.timeIntervalSinceNow) < 30 }
}
