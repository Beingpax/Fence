import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var showingSettings = false
    @State private var editing: FenceBlock?

    var body: some View {
        SkyPage(eyebrow: model.now.formatted(.dateTime.weekday(.wide).month(.wide).day()), title: headline, line: subline, mood: mood) {
            RoundButton(symbol: "gearshape.fill", label: "Settings") { showingSettings = true }
        } content: {
            if !model.isAuthorized { PermissionCard() } else if let blind = model.blind { BlindCard(block: blind) }
            CrowdedCard()
            ForEach(model.grants) { OpenCard(grant: $0) }
            if model.state.blocks.isEmpty { FirstBlockCard { editing = FenceBlock(name: "Distractions") } } else { blocks }
        }
        #if DEBUG
        .onAppear {
            editing = DebugLaunch.edited(in: model)
            showingSettings = UserDefaults.standard.string(forKey: "debugSheet") == "settings"
        }
        #endif
        .sheet(isPresented: $showingSettings) { SettingsView().environment(model) }
        .sheet(item: $editing) { block in BlockEditor(block: block, isNew: model.block(block.id) == nil).environment(model) }
    }

    private var headline: String {
        if !model.isAuthorized || (!model.isUp && model.blind != nil) { return "Fence needs you" }
        return model.isUp ? "The fence is up" : "All quiet"
    }

    private var subline: String {
        if !model.isAuthorized { return "Screen Time access is off." }
        if model.isUp { return model.active.count == 1 ? "\(model.active[0].name) has your back." : "\(model.active.count) blocks have your back." }
        if let blind = model.blind { return "\(blind.name) is waiting for Location." }
        if let next = model.upNext { return "\(next.block.name) starts \(FenceBlock.clock(next.start, from: model.now))." }
        for block in model.state.blocks where block.schedule.place != nil {
            if let when = block.startsWhen(from: model.now) { return "\(block.name) starts \(when)." }
        }
        return "Nothing is blocked."
    }

    private var blocks: some View {
        RowsCard {
            ForEach(model.state.blocks) { block in BlockRow(block: block) { editing = block } }
            Button { editing = FenceBlock() } label: {
                HStack(spacing: 14) {
                    Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 42, height: 42)
                    Text("New block").font(.rounded(.headline, .semibold))
                }
                .foregroundStyle(Palette.accent)
                .cardRow()
            }
            .buttonStyle(PressableStyle())
        }
    }

    private var mood: MascotMood {
        if !model.isAuthorized || model.blind != nil { return .worried }
        if !model.grants.isEmpty { return .resting }
        return model.state.blocks.isEmpty ? .thinking : .idle
    }
}

// MARK: - Parts

private struct FirstBlockCard: View {
    let make: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Make your first block")
            BigButton(title: "New block", action: make)
        }
        .card()
    }
}

private struct OpenCard: View {
    let grant: AccessGrant

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.open.fill").font(.title3).foregroundStyle(Palette.positiveText).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                TargetLabel(target: grant.target).lineLimit(1).fixedSize(horizontal: false, vertical: true)
                Text("Open for now").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(timerInterval: grant.start...grant.end, countsDown: true).font(.rounded(.title2, .bold)).monospacedDigit().frame(width: 72, alignment: .trailing)
        }
        .card()
    }
}

private struct CrowdedCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let over = model.isAuthorized ? model.state.leftOut(at: model.now) : (apps: 0, sites: 0), limit = EnforcementPlan.limit
        if over.apps > 0 {
            card("Some apps are still open", "iOS blocks \(limit) apps at a time, and your blocks have \(limit + over.apps). Pick categories instead.")
        } else if over.sites > 0 {
            card("Some websites are still open", "iOS blocks \(limit) websites at a time, and your blocks have more.")
        }
    }

    private func card(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(title)
            Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}

private struct BlindCard: View {
    @Environment(AppModel.self) private var model
    let block: FenceBlock

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Fence can’t see where you are")
            Text("\(block.name) \(until) until it can. It needs Location set to Always, with Precise Location on.")
                .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if PlaceWatcher.shared.canAsk {
                BigButton(title: "Continue", leadsOn: true) { Task { await PlaceWatcher.shared.ask() } }
            } else {
                BigButton(title: "Open Settings", action: PlaceWatcher.openSettings)
            }
        }
        .card()
    }

    private var until: String {
        if model.hold(on: block) != nil { return "stays locked" }
        if case .timeAndPlace(_, _, .both) = block.schedule { return "is on for all its hours" }
        return "stays on"
    }
}

struct PermissionCard: View {
    @Environment(AppModel.self) private var model
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Turn on Fence")
            Text(problem ?? "Fence can’t block anything without Screen Time access.")
                .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            BigButton(title: "Continue", leadsOn: true) {
                Task {
                    do { try await model.requestAuthorization(); problem = nil } catch { problem = error.permissionAdvice }
                }
            }
        }
        .card()
    }
}
