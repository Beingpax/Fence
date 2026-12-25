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
        switch DebugLaunch.step { case "when": _path = State(initialValue: [.when]); case "lock": _path = State(initialValue: [.when, .lock]); case "place": _path = State(initialValue: [.when, .place]); default: break }
        #endif
    }

    private var isLocked: Bool { !isNew && original.isLocked(at: model.now) }
    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && (!isLocked || model.canSave(draft)) && scheduleIsValid && draft.tooMuch == nil
    }
    private var scheduleIsValid: Bool {
        if case .windows(let windows) = draft.schedule { return !windows.isEmpty && windows.allSatisfy(\.isValid) }
        return true
    }

    private enum Route: Hashable {
        case when, lock, style, place

        static func to(_ step: EditorStep) -> [Route] {
            switch step { case .what: []; case .when: [.when]; case .lock: [.when, .lock] }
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
                    case .lock: page(.lock)
                    case .style: StylePicker(symbol: $draft.symbol, tint: $draft.tint)
                    case .place:
                        PlacePicker(start: draft.schedule.place) { place in
                            if draft.schedule.place == nil, draft.lock.method != .none { draft.lock.method = .place }
                            draft.schedule = .place(place)
                        }
                    }
                }
        }
        .interactiveDismissDisabled(draft != original)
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
                case .lock: lock.disabled(isLocked)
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
        case .lock: true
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
                SelectionList(selection: draft.selection, onlyApps: draft.mode == .allowOnly)
            }
            Button(draft.mode == .block ? "Choose apps and categories" : "Choose what stays open", systemImage: "plus.circle.fill") { picking = true }
                .fontWeight(.medium)
                .disabled(!model.isAuthorized || (isLocked && draft.mode == .allowOnly))
            if let tooMuch = draft.tooManyPicked { Text(tooMuch).font(.footnote).foregroundStyle(.red).listRowSeparator(.hidden) }
        } header: { Text("Apps") } footer: {
            if draft.blocksOnlySites { Text("Blocking a website leaves its app open.") }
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
                Label(site, systemImage: "globe").deleteDisabled(isLocked && original.sites.contains(site))
            }
            .onDelete { draft.sites.remove(atOffsets: $0) }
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

    private var chosenWhen: When {
        switch draft.schedule { case .always: .always; case .windows: .windows; case .timer: .timer; case .place: .place }
    }

    private func choose(_ kind: When) {
        guard kind != chosenWhen else { return }
        guard kind != .place else { return path.append(.place) }
        withAnimation {
            if draft.lock.method == .place { draft.lock.method = .typing }
            switch kind {
            case .place: break
            case .always: draft.schedule = .always
            case .windows: draft.schedule = .windows([ScheduleWindow()])
            case .timer: draft.schedule = .timer(minutes: 50)
            }
        }
    }

    private var whenDetail: String? {
        switch draft.schedule {
        case .always: nil
        case .windows(let windows): windows.first.map { "\($0.daysSummary), \($0.timesSummary)" + (windows.count > 1 ? " and \(windows.count - 1) more" : "") }
        case .timer(let minutes): "For \(Self.length(minutes))"
        case .place(let place): place.title
        }
    }

    private static func length(_ minutes: Int) -> String { Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide)) }

    @ViewBuilder private var when: some View {
        Section {
            ForEach(When.allCases, id: \.self) { kind in
                ChoiceRow(symbol: kind.symbol, color: kind.color, title: kind.title, detail: whenDetail, isOn: chosenWhen == kind) { choose(kind) }
            }
        }
        Section {
            switch draft.schedule {
            case .always: EmptyView()
            case .windows(let windows):
                ForEach(windows) { window in
                    WindowEditor(window: Binding(get: { window }, set: { replace(window.id, with: $0) }))
                }
                .onDelete { offsets in
                    var next = windows
                    next.remove(atOffsets: offsets)
                    draft.schedule = .windows(next)
                }
                .deleteDisabled(windows.count == 1)
                Button("Add another time", systemImage: "plus.circle.fill") { withAnimation { draft.schedule = .windows(windows + [ScheduleWindow(start: .init(hour: 21), end: .init(hour: 23))]) } }
            case .timer(let minutes):
                Picker("Runs for", selection: Binding(get: { minutes }, set: { draft.schedule = .timer(minutes: $0) })) {
                    ForEach([15, 25, 50, 90, 120, 180, 240], id: \.self) { Text(Self.length($0)).tag($0) }
                }
            case .place(let place):
                PlaceMap(place: place).listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
                Button { path.append(.place) } label: { LabeledContent { Text("Change").foregroundStyle(Palette.accent) } label: { Label(place.title, systemImage: "location.fill").foregroundStyle(Color.primary) } }
                if !model.canSeePlaces, !PlaceWatcher.shared.canAsk { Button("Open Settings", action: PlaceWatcher.openSettings) }
            }
        } footer: {
            if !scheduleIsValid { Text("Pick at least one day and 15 minutes.").foregroundStyle(.red) }
            else if draft.schedule.place != nil, !model.canSeePlaces { Text("Fence can’t see where you are. It needs Location set to Always, with Precise Location on.") }
        }
    }

    private func replace(_ id: UUID, with window: ScheduleWindow) {
        guard case .windows(var windows) = draft.schedule, let index = windows.firstIndex(where: { $0.id == id }) else { return }
        windows[index] = window
        draft.schedule = .windows(windows)
    }

    // MARK: Lock

    @ViewBuilder private var lock: some View {
        Section {
            ForEach(LockMethod.choices(atPlace: draft.schedule.place != nil)) { method in
                ChoiceRow(symbol: method.symbol, color: method.color, title: method.title, isOn: draft.lock.method == method) {
                    withAnimation { draft.lock.method = method }
                }
            }
        }
        switch draft.lock.method {
        case .none, .typing, .place: EmptyView()
        case .duration:
            Section { Picker("Locked for", selection: $draft.lock.duration) { ForEach(BlockLock.durations, id: \.self) { Text(BlockLock.name($0)).tag($0) } } }
        case .untilTime:
            Section {
                DatePicker("Locked until", selection: Binding(get: { draft.lock.untilTime.date(on: .now) }, set: { draft.lock.untilTime = TimeOfDay(date: $0) }), displayedComponents: .hourAndMinute)
            }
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
    case what, when, lock

    var id: Int { rawValue }
    var next: EditorStep? { EditorStep(rawValue: rawValue + 1) }
    var title: String {
        switch self { case .what: "What"; case .when: "When"; case .lock: "Lock" }
    }
    var question: String {
        switch self { case .what: "What should it block?"; case .when: "When should it be on?"; case .lock: "How strong?" }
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

private struct ChoiceRow: View {
    let symbol: String
    let color: Color
    let title: String
    var detail: String?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button { Haptics.shared.tap(); action() } label: {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(.white.opacity(0.22)) : AnyShapeStyle(color.gradient))
                    .frame(width: 40, height: 40)
                    .overlay { Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white) }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.rounded(.headline, .semibold))
                    if isOn, let detail { Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.title2)
                    .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.tertiary)).contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(isOn ? Color.white : .primary)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowBackground(Rectangle().fill(isOn ? AnyShapeStyle(Palette.accentSolid.gradient) : AnyShapeStyle(Palette.card)))
        .listRowSeparator(isOn ? .hidden : .automatic)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension LockMethod {
    var color: Color {
        switch self {
        case .none: .gray
        case .duration: .orange
        case .untilTime: .teal
        case .typing: .indigo
        case .place: .green
        }
    }
}

extension BlockLock {
    static func name(_ duration: TimeInterval) -> String {
        let units: Set<Duration.UnitsFormatStyle.Unit> = duration >= 86_400 ? [.days] : [.hours, .minutes]
        return Duration.seconds(duration).formatted(.units(allowed: units, width: .wide))
    }
}

extension TimeOfDay {
    init(date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        self.init(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }
}

private struct SelectionList: View {
    let selection: FamilyActivitySelection
    let onlyApps: Bool

    var body: some View {
        if !onlyApps { ForEach(Array(selection.categoryTokens), id: \.self) { Label($0) } }
        ForEach(Array(selection.applicationTokens), id: \.self) { Label($0) }
        if !onlyApps { ForEach(Array(selection.webDomainTokens), id: \.self) { Label($0) } }
    }
}

private struct WindowEditor: View {
    @Binding var window: ScheduleWindow

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach(Weekday.ordered) { day in
                    let on = window.days.contains(day)
                    Button { if on { window.days.remove(day) } else { window.days.insert(day) } } label: {
                        Text(day.symbol).font(.rounded(.subheadline, .semibold))
                            .foregroundStyle(on ? .white : .primary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(on ? AnyShapeStyle(Palette.accentSolid) : AnyShapeStyle(Palette.well), in: .circle)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(day.title)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            HStack {
                time("From", $window.start)
                Spacer()
                time(window.isOvernight ? "Next day" : "To", $window.end)
            }
        }
        .padding(.vertical, 6)
    }

    private func time(_ label: String, _ value: Binding<TimeOfDay>) -> some View {
        HStack(spacing: 8) {
            Text(label).foregroundStyle(.secondary).contentTransition(.opacity)
            DatePicker(label, selection: Binding(get: { value.wrappedValue.date(on: .now) }, set: { value.wrappedValue = TimeOfDay(date: $0) }), displayedComponents: .hourAndMinute)
                .labelsHidden()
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
