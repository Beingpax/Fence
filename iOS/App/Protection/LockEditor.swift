import SwiftUI

/// The whole lock: when, how to get out, and what else it holds.
struct LockEditor: View {
    enum Part: String, Identifiable { case when, wayOut, rails; var id: String { rawValue } }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FenceLock
    @State private var rails: Set<Guardrail>
    @State private var settingHours = false
    /// Set the moment it locks, so the page stays as it was until it closes.
    @State private var shut: Hold?

    private let original: FenceLock
    private let originalRails: Set<Guardrail>
    private let start: Part

    init(lock: FenceLock, rails: Set<Guardrail>, opensAt start: Part) {
        self.start = start
        (original, originalRails) = (lock, rails)
        (_draft, _rails) = (State(initialValue: lock), State(initialValue: rails))
    }

    private var hasChanged: Bool { draft != original || rails != originalRails }
    private var isFrozen: Bool { shut == nil && !model.canChangeLock }

    var body: some View {
        NavigationStack {
            ScrollViewReader { page in
                Form {
                    if isFrozen { Section { Label("It’s locked. You can only add to it.", systemImage: "lock.fill").foregroundStyle(Palette.accent) } }
                    question("When is it locked?")
                    Section {
                        ForEach(FenceLock.When.allCases) { when in
                            ChoiceRow(symbol: when.symbol, color: when.color, title: when.title, detail: isFrozen && when == .schedule ? draft.windows.summary : nil, isOn: draft.when == when) { choose(when) }
                                .disabled(isFrozen && draft.when != when)
                        }
                    }
                    .allowsHitTesting(!isFrozen)
                    if draft.when == .schedule, !isFrozen { WeekSection(windows: draft.windows) { settingHours = true } }
                    question("How do you get out?")
                    Section {
                        ForEach(FenceLock.WayOut.allCases) { way in
                            ChoiceRow(symbol: way.symbol, color: way.color, title: way.title, isOn: draft.wayOut == way) { withAnimation { draft.wayOut = way } }
                                .disabled(way == .waiting && draft.when == .always || isFrozen && draft.wayOut != way)
                        }
                    } footer: {
                        if let note { Text(note) }
                    }
                    .allowsHitTesting(!isFrozen)
                    question("While it’s locked").id(Part.rails)
                    Section { ForEach(Guardrail.allCases) { toggle($0) } }
                }
                .allowsHitTesting(shut == nil)
                // The other two are on screen already.
                .onAppear { if start == .rails { page.scrollTo(Part.rails, anchor: .top) } }
            }
            .listSectionSpacing(.compact)
            .safeAreaBar(edge: .bottom) { bottom.padding(.horizontal, 20).padding(.vertical, 8).column() }
            .navigationTitle("Lock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() } } }
        }
        .interactiveDismissDisabled(hasChanged)
        .fullScreenCover(isPresented: $settingHours) {
            WeekPage("When it’s locked", windows: draft.windows) { (draft.when, draft.windows) = (.schedule, $0) }
        }
    }

    private func question(_ text: String) -> some View {
        // A section of its own, or the first row under it loses its round corners.
        Section {
            Text(text).font(.rounded(.title, .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
        }
    }

    private func toggle(_ rail: Guardrail) -> some View {
        let isOn = rails.contains(rail)
        return Toggle(isOn: Binding(get: { isOn }, set: { on in withAnimation { if on { rails.insert(rail) } else { rails.remove(rail) } } })) {
            HStack(spacing: 14) {
                IconTile(symbol: rail.symbol, color: isOn ? Palette.accentSolid : .gray, size: 40)
                Text(rail.title).font(.rounded(.headline, .semibold))
            }
        }
        .tint(Palette.positive)
        .disabled(shut == nil && !model.canChange(rail))
        .accessibilityHint(rail.detail)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
    }

    @ViewBuilder private var bottom: some View {
        if isFrozen {
            BigButton(title: "Save") { model.add(rails); dismiss() }.disabled(!hasChanged)
        } else if let hold = shut ?? model.holding(with: draft) {
            SlideToLock(title: SlideToLock.title(for: hold, at: model.now), lock: {
                shut = hold
                model.set(draft, rails)
                return LockWords(hold: model.state.ownHold(at: .now), at: .now)
            }, done: { dismiss() })
            .padding(.top, 6)
        } else {
            BigButton(title: "Save") { model.set(draft, rails); dismiss() }.disabled(!hasChanged)
        }
    }

    private func choose(_ when: FenceLock.When) {
        guard when != draft.when else { return }
        guard when != .schedule || !draft.windows.isEmpty else { return settingHours = true }
        withAnimation {
            draft.when = when
            if when == .always { draft.wayOut = .code }
        }
    }

    private var note: String? {
        if draft.when == .always { return "Always never ends, so there has to be a code." }
        guard draft.wayOut == .waiting else { return nil }
        if draft.when == .withBlocks { return "A block that never ends still takes the code." }
        if draft.when == .schedule, let start = draft.windows.nextOpening(after: model.now), draft.windows.stretch(at: start) == nil { return "These hours never end, so there has to be a code." }
        return nil
    }
}

extension FenceLock.When {
    var color: Color { switch self { case .withBlocks: .indigo; case .schedule: .orange; case .byHand: .teal; case .always: .pink } }
}

extension FenceLock.WayOut {
    var color: Color { switch self { case .code: .indigo; case .waiting: .orange } }
}
