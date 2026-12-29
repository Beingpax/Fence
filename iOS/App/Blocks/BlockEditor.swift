@preconcurrency import FamilyControls
@preconcurrency import ManagedSettings
import SwiftUI

struct BlockEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FenceBlock
    @State private var path: [Route] = []
    @State private var picking = false
    @State private var entry = SiteEntry()
    @State private var refusals = 0
    @State private var settingHours = false
    @State private var confirmingDelete = false
    @State private var confirmingDiscard = false
    @FocusState private var naming: Bool

    let isNew: Bool
    private let original: FenceBlock

    init(block: FenceBlock, isNew: Bool) {
        original = block
        self.isNew = isNew
        _draft = State(initialValue: block)
        #if DEBUG
        switch DebugLaunch.step { case "when": _path = State(initialValue: [.when]); case "hours": (_path, _settingHours) = (State(initialValue: [.when]), State(initialValue: true)); case "place": _path = State(initialValue: [.when, .place]); default: break }
        #endif
    }

    private var isLocked: Bool { !isNew && model.hold(on: original) != nil }
    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && (!isLocked || model.canSave(draft)) && scheduleIsValid && draft.tooMuch == nil
    }
    private var scheduleIsValid: Bool {
        !chosenWhen.contains(.windows) || (!draft.schedule.windows.isEmpty && draft.schedule.windows.allSatisfy(\.isValid))
    }

    private enum Route: Hashable {
        case when, style, place

        static func to(_ step: EditorStep) -> [Route] {
            switch step { case .what: []; case .when: [.when] }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            page(.what)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark", role: .cancel) { if draft == original { dismiss() } else { confirmingDiscard = true } }
                            .confirmationDialog("Discard your changes?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                                Button("Discard changes", role: .destructive) { dismiss() }
                            }
                    }
                }
                .familyActivityPicker(title: draft.mode == .block ? "What to block" : "What stays open", isPresented: $picking, selection: $draft.selection)
                .onAppear { if isNew, draft.name.isEmpty { naming = true } }
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .when: page(.when)
                    case .style: StylePicker(symbol: $draft.symbol, tint: $draft.tint)
                    case .place:
                        PlacePicker(start: draft.schedule.place) { place in
                            follow(draft.schedule.windows, at: place)
                        }
                    }
                }
        }
        .interactiveDismissDisabled(draft != original)
        .fullScreenCover(isPresented: $settingHours) {
            WeekPage("When it’s on", windows: draft.schedule.windows) { follow($0, at: draft.schedule.place) }
        }
    }

    private func page(_ step: EditorStep) -> some View {
        ScrollViewReader { list in
            Form {
                Section {
                    Text(step.question).font(.rounded(.largeTitle, .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                }
                if isLocked { lockedNote(step) }
                switch step {
                case .what:
                    header
                    apps
                    sites
                    if !isNew { delete }
                case .when: when.disabled(isLocked)
                }
            }
            .onChange(of: refusals) { if step == .what { withAnimation { list.scrollTo(Self.siteField, anchor: .center) } } }
        }
        .listSectionSpacing(.compact)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            Group {
                if let next = step.next { BigButton(title: "Next", leadsOn: true) { go(to: next) }.disabled(!isAnswered(step)) }
                else { BigButton(title: "Save", action: save).disabled(!canSave) }
            }
            .padding(.horizontal, 20).padding(.vertical, 8).column()
        }
        .navigationTitle(isNew ? "New block" : draft.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { StepBar(current: step) { go(to: $0) } }
            if !isNew {
                ToolbarItem(placement: .confirmationAction) { Button("Save", systemImage: "checkmark", role: .confirm, action: save).disabled(!canSave) }
            }
        }
    }

    private func isAnswered(_ step: EditorStep) -> Bool {
        switch step {
        case .what: !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && draft.tooMuch == nil
        case .when: scheduleIsValid
        }
    }

    private func go(to step: EditorStep) {
        addSite()
        guard entry.problem == nil, EditorStep.allCases.prefix(step.rawValue).allSatisfy(isAnswered) else { return Haptics.shared.refuse() }
        naming = false
        path = Route.to(step)
    }

    private func save() {
        addSite()
        guard entry.problem == nil else { path = []; return }
        model.save(draft)
        dismiss()
    }

    private var header: some View {
        Section {
            HStack(spacing: 16) {
                NavigationLink(value: Route.style) { BlockIcon(symbol: draft.symbol, color: draft.tint.color, size: 56) }
                    .navigationLinkIndicatorVisibility(.hidden)
                    .buttonStyle(PressableStyle())
                    .fixedSize()
                    .accessibilityLabel("Change icon and colour")
                TextField("Name", text: $draft.name).font(.rounded(.title2, .bold)).focused($naming).submitLabel(.done)
            }
            .listRowInsets(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
        }
    }

    private static let siteField = "site field"

    private func lockedWords(_ step: EditorStep) -> String {
        if draft.tooMuch == nil, !model.canSave(draft) { return "iOS blocks \(EnforcementPlan.limit) apps and \(EnforcementPlan.limit) sites at a time, and this would push out ones that are locked. Take off what you just added." }
        return step == .what ? "\(model.summary(original).text). You can add to it, but not take away." : "This stays as it is while the block is locked."
    }

    private func lockedNote(_ step: EditorStep) -> some View {
        Section {
            Label(lockedWords(step), systemImage: "lock.fill")
                .foregroundStyle(Palette.accent)
        }
    }

    // MARK: Apps

    private var apps: some View {
        Section {
            Picker("Mode", selection: Binding(get: { draft.mode }, set: { change(mode: $0) })) {
                Text("Block these").tag(FenceBlock.Mode.block)
                Text("Allow only these").tag(FenceBlock.Mode.allowOnly)
            }
            .pickerStyle(.segmented)
            .disabled(isLocked)
            .listRowSeparator(.hidden)
            if !draft.selection.categoryTokens.isEmpty || !draft.selection.applicationTokens.isEmpty || !draft.selection.webDomainTokens.isEmpty {
                SelectionList(selection: $draft.selection, onlyApps: draft.mode == .allowOnly, locked: isLocked ? original.selection : nil)
            }
            Button(draft.mode == .block ? "Choose apps and categories" : "Choose what stays open", systemImage: "plus.circle.fill") { picking = true }
                .fontWeight(.medium)
                .disabled(!model.isAuthorized || (isLocked && draft.mode == .allowOnly))
            if let tooMuch = draft.tooManyPicked { Text(tooMuch).font(.footnote).foregroundStyle(.red).listRowSeparator(.hidden) }
        } header: { Text("Apps") } footer: {
            if draft.blocksOnlySites { Text("A website’s app can stay open. Add the app too.") }
        }
    }

    private func change(mode: FenceBlock.Mode) {
        guard mode != draft.mode else { return }
        draft.mode = mode
        // "Allow only" works app by app, so its picker turns a category into its apps.
        draft.selection = FamilyActivitySelection(includeEntireCategory: mode == .allowOnly)
    }

    // MARK: Sites

    private var sites: some View {
        Section {
            ForEach(draft.sites, id: \.self) { site in
                RemovableRow(canRemove: !isLocked || !original.sites.contains(site), name: site) { draft.sites.removeAll { $0 == site } } label: {
                    Label(site, systemImage: "globe")
                }
            }
            SiteField(entry: $entry, add: addSite).id(Self.siteField)
        } header: { Text(draft.mode == .allowOnly ? "Websites to block" : "Websites") } footer: {
            if let tooMany = draft.tooManySites { Text(tooMany).foregroundStyle(.red) }
        }
    }

    private func addSite() {
        if !withAnimation(.default, { entry.add(to: &draft.sites) }) { refusals += 1 }
    }

    // MARK: When

    private enum When: CaseIterable, Hashable {
        case always, windows, timer, place

        var title: String {
            switch self { case .always: "Always"; case .windows: "On a schedule"; case .timer: "When I start it"; case .place: "At a place" }
        }
        var symbol: String {
            switch self { case .always: "infinity"; case .windows: "calendar"; case .timer: "timer"; case .place: "location.fill" }
        }
        var color: Color {
            switch self { case .always: .indigo; case .windows: .orange; case .timer: .teal; case .place: .green }
        }
    }

    private var chosenWhen: Set<When> {
        switch draft.schedule { case .always: [.always]; case .windows: [.windows]; case .timer: [.timer]; case .place: [.place]; case .timeAndPlace: [.windows, .place] }
    }

    /// A schedule and a place can go together. Always and the timer stand alone, and one is always chosen.
    private func choose(_ kind: When) {
        let isBoth = chosenWhen.count > 1
        guard isBoth || !chosenWhen.contains(kind) else { return }
        guard isBoth || kind != .place else { return path.append(.place) }
        guard isBoth || kind != .windows else { return settingHours = true }
        withAnimation {
            switch kind {
            case .always: draft.schedule = .always
            case .timer: draft.schedule = .timer(minutes: 50)
            case .windows: follow([], at: draft.schedule.place)
            case .place: follow(draft.schedule.windows, at: nil)
            }
        }
    }

    private func follow(_ windows: [ScheduleWindow], at place: Place?) {
        draft.schedule = .following(windows, at: place, match: draft.schedule.match)
    }

    private func detail(of kind: When) -> String? {
        switch kind {
        // The week below says its hours.
        case .always, .windows: return nil
        case .timer:
            if case .timer(let minutes) = draft.schedule { return "For \(BlockSchedule.length(minutes))" }
            return nil
        case .place: return draft.schedule.place?.title
        }
    }

    @ViewBuilder private var when: some View {
        Section {
            ForEach(When.allCases, id: \.self) { kind in
                ChoiceRow(symbol: kind.symbol, color: kind.color, title: kind.title, detail: detail(of: kind), isOn: chosenWhen.contains(kind)) { choose(kind) }
            }
        }
        if case .timeAndPlace(let windows, let place, let match) = draft.schedule {
            Section {
                Picker("Schedule and place", selection: Binding(get: { match }, set: { draft.schedule = .timeAndPlace(windows, place, $0) })) {
                    Text("Both at once").tag(BlockSchedule.Match.both)
                    Text("Either one").tag(BlockSchedule.Match.either)
                }
                .pickerStyle(.segmented)
            }
        }
        if chosenWhen.contains(.windows) { WeekSection(windows: draft.schedule.windows) { settingHours = true } }
        if case .timer(let minutes) = draft.schedule {
            Section {
                Picker("Runs for", selection: Binding(get: { minutes }, set: { draft.schedule = .timer(minutes: $0) })) {
                    ForEach(BlockSchedule.runs, id: \.self) { Text(BlockSchedule.length($0)).tag($0) }
                }
            }
        }
        if let place = draft.schedule.place { placeSection(place) }
    }

    private func placeSection(_ place: Place) -> some View {
        Section {
            PlaceMap(place: place).listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
            Button { path.append(.place) } label: { LabeledContent { Text("Change").foregroundStyle(Palette.accent) } label: { Label(place.title, systemImage: "location.fill").foregroundStyle(Color.primary) } }
            if !model.canSeePlaces, !PlaceWatcher.shared.canAsk { Button("Open Settings", action: PlaceWatcher.openSettings) }
        } footer: {
            if !model.canSeePlaces { Text("Fence can’t see where you are. It needs Location set to Always, with Precise Location on.") }
        }
    }

    private var delete: some View {
        Section {
            Button("Delete block", role: .destructive) { confirmingDelete = true }
                .frame(maxWidth: .infinity)
                .disabled(isLocked)
                .confirmationDialog("Delete “\(original.name)”?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { model.delete(original.id); dismiss() }
                }
        }
    }
}

enum EditorStep: Int, CaseIterable, Identifiable {
    case what, when

    var id: Int { rawValue }
    var next: EditorStep? { EditorStep(rawValue: rawValue + 1) }
    var title: String {
        switch self { case .what: "What"; case .when: "When" }
    }
    var question: String {
        switch self { case .what: "What should it block?"; case .when: "When should it be on?" }
    }
}

private struct StepBar: View {
    let current: EditorStep
    let go: (EditorStep) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(EditorStep.allCases) { step in
                Button { if step != current { go(step) } } label: {
                    Capsule().fill(step.rawValue <= current.rawValue ? AnyShapeStyle(Palette.accentSolid) : AnyShapeStyle(Color(uiColor: .systemFill)))
                        .frame(width: 36, height: 6)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(step.title)
                .accessibilityAddTraits(step == current ? .isSelected : [])
            }
        }
    }
}

extension BlockSchedule {
    static let runs = [15, 25, 50, 90, 120, 180, 240]
    static func length(_ minutes: Int) -> String { Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide)) }
}

extension TimeOfDay {
    init(date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        self.init(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }
}

private struct SelectionList: View {
    @Binding var selection: FamilyActivitySelection
    let onlyApps: Bool
    /// What a lock holds. Nil when nothing does.
    let locked: FamilyActivitySelection?

    var body: some View {
        if !onlyApps { rows(\.categoryTokens) { Label($0) } }
        rows(\.applicationTokens) { Label($0) }
        if !onlyApps { rows(\.webDomainTokens) { Label($0) } }
    }

    private func rows<Token: Hashable>(_ tokens: WritableKeyPath<FamilyActivitySelection, Set<Token>>, label: @escaping (Token) -> some View) -> some View {
        ForEach(Array(selection[keyPath: tokens]), id: \.self) { token in
            RemovableRow(canRemove: canRemove(token, from: tokens)) {
                selection[keyPath: tokens].remove(token)
                // Left in, its category would tick the app again in Apple's picker.
                if onlyApps { selection.categoryTokens = [] }
            } label: { label(token) }
        }
    }

    private func canRemove<Token: Hashable>(_ token: Token, from tokens: KeyPath<FamilyActivitySelection, Set<Token>>) -> Bool {
        guard let locked else { return true }
        return !onlyApps && !locked[keyPath: tokens].contains(token)
    }
}

private struct RemovableRow<Content: View>: View {
    let canRemove: Bool
    var name: String?
    let remove: () -> Void
    @ViewBuilder let label: Content

    var body: some View {
        HStack {
            label.frame(maxWidth: .infinity, alignment: .leading)
            if canRemove {
                Button { withAnimation(.smooth(duration: 0.3), remove) } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.tertiary).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(name.map { "Remove \($0)" } ?? "Remove")
                .padding(.vertical, -8).padding(.trailing, -12)
            }
        }
        .swipeActions(edge: .trailing) {
            if canRemove { Button("Remove", systemImage: "trash", role: .destructive, action: remove) }
        }
    }
}

private struct StylePicker: View {
    @Binding var symbol: String
    @Binding var tint: BlockTint

    private static let symbols: [(name: String, title: String)] = [
        ("hand.raised.fill", "Hand"), ("moon.stars.fill", "Night"), ("sun.max.fill", "Sun"), ("book.fill", "Book"), ("briefcase.fill", "Work"), ("graduationcap.fill", "Study"),
        ("gamecontroller.fill", "Games"), ("play.rectangle.fill", "Video"), ("bubble.left.fill", "Chat"), ("newspaper.fill", "News"), ("cart.fill", "Shopping"), ("bed.double.fill", "Sleep"),
        ("figure.run", "Exercise"), ("fork.knife", "Food"), ("heart.fill", "Heart"), ("leaf.fill", "Leaf"), ("house.fill", "Home"), ("sparkles", "Sparkles"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                BlockIcon(symbol: symbol, color: tint.color, size: 88).padding(.vertical, 12)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 8), spacing: 4) {
                    ForEach(BlockTint.allCases) { option in
                        Button { tint = option } label: {
                            Circle().fill(option.color.gradient).padding(5)
                                .overlay { Circle().strokeBorder(option == tint ? Color.primary : .clear, lineWidth: 2) }
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(option.rawValue.capitalized)
                        .accessibilityAddTraits(option == tint ? .isSelected : [])
                    }
                }
                .card(padding: 12)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                    ForEach(Self.symbols, id: \.name) { option in
                        let on = option.name == symbol
                        Button { symbol = option.name } label: {
                            Image(systemName: option.name).font(.title3).frame(maxWidth: .infinity, minHeight: 48)
                                .foregroundStyle(on ? .white : .primary)
                                .background(on ? AnyShapeStyle(tint.color.gradient) : AnyShapeStyle(Palette.well), in: .rect(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(option.title)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .card(padding: 12)
            }
            .padding(Metrics.side)
            .column()
        }
        .background(Palette.page)
        .navigationTitle("Icon and colour")
        .navigationBarTitleDisplayMode(.inline)
    }
}
