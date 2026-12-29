import Foundation
@preconcurrency import FamilyControls
@preconcurrency import ManagedSettings

struct EnforcementPlan: Equatable, @unchecked Sendable {
    /// Each goes in its own store: iOS adds stores together, so the strictest always wins.
    struct Shield: Equatable {
        var id: UUID
        var apps: Set<ApplicationToken> = []
        var categories: Set<ActivityCategoryToken> = []
        var sites: Set<WebDomainToken> = []
        var allApps = false
        var openApps: Set<ApplicationToken> = []
        var openSites: Set<WebDomainToken> = []
    }

    /// Counted across every block. One more and iOS quietly stops blocking all of them.
    static let limit = 50

    var shields: [Shield] = []
    var typedSites: [String] = []
    var guardrails: Set<Guardrail> = []

    var apps: Set<ApplicationToken> { shields.reduce(into: []) { $0.formUnion($1.apps) } }
    var pickedSites: Set<WebDomainToken> { shields.reduce(into: []) { $0.formUnion($1.sites) } }

    init(state: FenceState, grants: [AccessGrant], now: Date) {
        let active = Self.ranked(state, at: now)
        var openApps: Set<ApplicationToken> = [], openSites: Set<WebDomainToken> = [], openCategories: Set<ActivityCategoryToken> = []
        for grant in grants where grant.isRunning(at: now) {
            switch grant.target {
            case .app(let token): openApps.insert(token)
            case .site(let token): openSites.insert(token)
            case .category(let token): openCategories.insert(token)
            }
        }

        let allowed = active.filter { $0.mode == .allowOnly }.map(\.selection.applicationTokens)
        var stayingOpen = openApps
        if let first = allowed.first { _ = Self.fitting(allowed.dropFirst().reduce(first) { $0.intersection($1) }, beside: &stayingOpen) }

        var apps: Set<ApplicationToken> = [], sites: Set<WebDomainToken> = []
        for block in active {
            var shield = Shield(id: block.id)
            shield.openSites = openSites
            switch block.mode {
            case .block:
                shield.apps = Self.fitting(block.selection.applicationTokens.subtracting(openApps), beside: &apps)
                shield.categories = block.selection.categoryTokens.subtracting(openCategories)
                shield.sites = Self.fitting(block.selection.webDomainTokens.subtracting(openSites), beside: &sites)
                shield.openApps = openApps
            case .allowOnly:
                shield.allApps = true
                shield.openApps = stayingOpen
            }
            shields.append(shield)
        }

        typedSites = Self.sites(in: state, at: now)
        if state.isLocked(at: now) { guardrails = state.guardrails }
    }

    /// Locked blocks first, so nothing switched on later can push theirs out.
    private static func ranked(_ state: FenceState, at now: Date) -> [FenceBlock] {
        let active = state.active(at: now)
        func isLocked(_ block: FenceBlock) -> Bool { state.hold(on: block, at: now) != nil }
        return active.filter(isLocked).sorted { ($0.onSince ?? .distantPast) < ($1.onSince ?? .distantPast) } + active.filter { !isLocked($0) }
    }

    static func fitting<T: Hashable & Encodable>(_ tokens: Set<T>, beside held: inout Set<T>) -> Set<T> {
        let new = tokens.subtracting(held), room = max(0, limit - held.count)
        if new.count <= room { held.formUnion(new); return tokens }
        // A set's order changes from launch to launch, and the app and the monitor must agree.
        let encoder = JSONEncoder()
        let ordered = new.map { ((try? encoder.encode([$0])).map { String(decoding: $0, as: UTF8.self) } ?? "", $0) }.sorted { $0.0 < $1.0 }
        held.formUnion(ordered.prefix(room).map(\.1))
        return tokens.intersection(held)
    }

    static func sites(in state: FenceState, at now: Date) -> [String] {
        var seen: Set<String> = []
        return Array(ranked(state, at: now).flatMap(\.sites).filter { seen.insert($0).inserted }.prefix(limit))
    }
}

extension FenceState {
    func heldByLocks(at now: Date) -> EnforcementPlan {
        EnforcementPlan(state: FenceState(blocks: blocks.filter { hold(on: $0, at: now) != nil }, guardrails: guardrails, lock: lock), grants: [], now: now)
    }

    func leftOut(at now: Date) -> (apps: Int, sites: Int) {
        let plan = EnforcementPlan(state: self, grants: [], now: now), on = active(at: now)
        let named = on.filter { $0.mode == .block }
        return (Set(named.flatMap(\.selection.applicationTokens)).count - plan.apps.count,
                Set(on.flatMap(\.sites)).count - plan.typedSites.count + Set(named.flatMap(\.selection.webDomainTokens)).count - plan.pickedSites.count)
    }
}

extension FenceBlock {
    var tooMuch: String? { tooManyPicked ?? tooManySites }

    var tooManySites: String? {
        sites.count > EnforcementPlan.limit ? "iOS can block \(EnforcementPlan.limit) websites. You’ve added \(sites.count)." : nil
    }

    var tooManyPicked: String? {
        let limit = EnforcementPlan.limit
        if selection.applicationTokens.count > limit {
            return mode == .block ? "iOS can block \(limit) apps by name. You’ve picked \(selection.applicationTokens.count). Tick their categories instead."
                : "iOS can keep \(limit) apps open. You’ve picked \(selection.applicationTokens.count)."
        }
        if mode == .block, selection.webDomainTokens.count > limit { return "iOS can block \(limit) of these websites. You’ve picked \(selection.webDomainTokens.count)." }
        return nil
    }
}

enum Enforcer {
    private static let blockPrefix = "block."
    private static let sitesStore = ManagedSettingsStore.Name("sites")
    private static let guardStore = ManagedSettingsStore.Name("protection")

    static var isAuthorized: Bool {
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved, .approvedWithDataAccess: true
        default: false
        }
    }

    /// If the saved blocks can't be read, what's held stays held.
    static func applySaved(now: Date = .now) {
        var last: (plan: EnforcementPlan, wakeups: [Wakeup])?
        // The app may save something newer while this is being applied.
        for _ in 0..<3 {
            guard let state = FenceState.load() else { return Shared.log.error("No state to apply; leaving limits as they are") }
            let grants = AccessGrant.load(now: now)
            let plan = EnforcementPlan(state: state, grants: grants, now: now)
            guard plan != last?.plan else { break }
            apply(plan)
            last = (plan, Wakeup.plan(state: state, grants: grants, now: now))
        }
        if let last { Wakeup.scheduleFromMonitor(last.wakeups, now: now) }
    }

    static func apply(_ plan: EnforcementPlan) {
        let wanted = Set(plan.shields.map { ManagedSettingsStore.Name(blockPrefix + $0.id.uuidString) })
        for shield in plan.shields { apply(shield, to: ManagedSettingsStore(named: .init(blockPrefix + shield.id.uuidString))) }
        for name in ManagedSettingsStore.stores where !wanted.contains(name) && ![sitesStore, guardStore, .default].contains(name) {
            let store = ManagedSettingsStore(named: name)
            store.clearAllSettings()
            store.deleteStore()
        }

        let domains = Set(plan.typedSites.map { WebDomain(domain: $0) })
        ManagedSettingsStore(named: sitesStore).webContent.blockedByFilter =
            domains.isEmpty ? nil : .specific(domains)

        let store = ManagedSettingsStore(named: guardStore)
        // Nil hands the setting back rather than forcing it off.
        func held(_ rail: Guardrail) -> Bool? { plan.guardrails.contains(rail) ? true : nil }
        store.application.denyAppRemoval = held(.keepApps)
        store.application.blockedApplications = plan.guardrails.contains(.noAppStore) ? [Application(bundleIdentifier: "com.apple.AppStore")] : nil
        store.application.denyAppInstallation = held(.noNewApps)
        store.dateAndTime.requireAutomaticDateAndTime = held(.clock)
        store.appStore.denyInAppPurchases = held(.purchases)
        Shared.log.info("Applied \(plan.shields.count) shields, \(domains.count) sites, \(plan.guardrails.count) guardrails")
    }

    private static func apply(_ shield: EnforcementPlan.Shield, to store: ManagedSettingsStore) {
        store.shield.applications = shield.apps.isEmpty ? nil : shield.apps
        store.shield.webDomains = shield.sites.isEmpty ? nil : shield.sites
        if shield.allApps {
            store.shield.applicationCategories = .all(except: shield.openApps)
            store.shield.webDomainCategories = nil
        } else if shield.categories.isEmpty {
            store.shield.applicationCategories = nil
            store.shield.webDomainCategories = nil
        } else {
            store.shield.applicationCategories = .specific(shield.categories, except: shield.openApps)
            store.shield.webDomainCategories = .specific(shield.categories, except: shield.openSites)
        }
    }
}
