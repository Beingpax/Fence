@preconcurrency import FamilyControls
import SwiftUI

struct OnboardingView: View {
    enum Page: Int, CaseIterable { case welcome, tryIt, access, choose, lock, done }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @State private var page = Page.welcome
    @State private var forward = true
    @State private var cameFromTrying = false
    @State private var block = FenceBlock(name: "Distractions", symbol: "hand.raised.fill", tint: .indigo)
    @State private var practising = false
    @State private var reached = "Feed"
    @State private var hasPractised = false
    @State private var picking = false
    @State private var entry = SiteEntry()
    @State private var choosingPlace = false
    @State private var asking = false
    @State private var problem: String?
    @State private var isUp = false
    @State private var ripple = 0
    @State private var hasArrived = false
    @State private var sheetTop: CGFloat = 230
    @State private var dock = CGRect.zero
    @State private var stageHeight: CGFloat = 0
    @State private var landscape = Landscape()
    @ScaledMetric(relativeTo: .largeTitle) private var headline = 50

    var body: some View {
        ZStack(alignment: .bottom) {
            FenceStage(landscape: landscape, mood: mood, spot: spot, sheetTop: sheetTop, dock: dock, isUp: isUp, hasArrived: hasArrived, ripple: ripple, height: $stageHeight)
            Group {
                switch page {
                case .welcome: welcome
                case .tryIt: tryIt
                case .access: access
                case .choose: choose
                case .lock, .done:
                    ZStack {
                        lock.opacity(page == .done ? 0 : 1).accessibilityHidden(page == .done)
                        if page == .done { finished.transition(.opacity) }
                    }
                }
            }
            .transition(turning)
            .id(page == .done ? .lock : page)
        }
        .onAppear {
            #if DEBUG
            if let start = Page(rawValue: UserDefaults.standard.integer(forKey: "debugPage")) { page = start }
            #endif
            hasArrived = true
        }
        .familyActivityPicker(title: "What takes your time?", isPresented: $picking, selection: $block.selection)
        .sheet(isPresented: $choosingPlace) {
            NavigationStack {
                PlacePicker(start: block.schedule.place) { place in
                    withAnimation(.smooth) { block.schedule = .place(place); block.lock.method = .place }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { choosingPlace = false } } }
            }
        }
        .fullScreenCover(isPresented: $practising) {
            PretendReach(app: reached) {
                practising = false
                withAnimation(FenceStage.glide(reduceMotion)) { hasPractised = true }
            }
            .environment(model)
        }
    }

    private var mood: MascotMood {
        switch page {
        case .welcome: .hello
        case .tryIt: hasPractised ? .happy : .curious
        case .access: problem == nil ? .idle : .worried
        case .choose: block.isEmpty ? .thinking : .happy
        case .lock: isUp ? .cheer : .proud
        case .done: .cheer
        }
    }

    private var spot: FenceStage.Spot {
        switch page {
        case .welcome: .open
        case .tryIt: .dock
        case .access, .choose, .done: .sheet
        case .lock: isUp ? .fence(height: largeType ? 160 : 250, size: largeType ? 0.6 : 1) : .sheet
        }
    }

    private var turning: AnyTransition {
        if reduceMotion { return .opacity }
        let side: CGFloat = forward ? 44 : -44
        return .asymmetric(insertion: .modifier(active: Turned(x: side, gone: 1), identity: Turned(x: 0, gone: 0)),
                           removal: .modifier(active: Turned(x: -side, gone: 1), identity: Turned(x: 0, gone: 0)))
    }

    private func go(_ next: Page) {
        forward = next.rawValue > page.rawValue
        cameFromTrying = page == .tryIt
        Haptics.shared.tap()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.5)) { page = next }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Put a fence around the apps that take your time.")
                .font(.system(size: min(headline, 68), weight: .bold, design: .rounded))
                .minimumScaleFactor(0.6)
                .frame(maxHeight: .infinity, alignment: .bottomLeading)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.3), radius: 10)
                .accessibilityAddTraits(.isHeader)
                .revealOnAppear(delay: 0.25)
            BigButton(title: "Get started", leadsOn: true) { go(.tryIt) }.revealOnAppear(delay: 0.9, duration: 0.5)
        }
        .padding(.horizontal, 24).padding(.bottom, 44)
        .column()
        .ignoresSafeArea(edges: .bottom)
    }

    private var tryIt: some View {
        VStack(spacing: 0) {
            HStack {
                RoundButton(symbol: "chevron.backward", label: "Back") { go(.welcome) }
                Spacer()
                if !hasPractised {
                    Button(action: leaveTrying) { Text("Skip").font(.rounded(.headline, .semibold)).padding(.horizontal, 12).frame(minHeight: 44).contentShape(.rect) }.buttonStyle(PressableStyle())
                }
            }
            Text(hasPractised ? "That’s all there is to it" : "Tap the one you’d open without thinking")
                .font(.rounded(.largeTitle, .bold)).accessibilityAddTraits(.isHeader)
                .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: .black.opacity(0.3), radius: 10)
            .padding(.top, 14)
            Spacer(minLength: 0)
            PretendDock(frame: $dock) { reached = $0; practising = true }.padding(.horizontal, -8)
            if hasPractised { BigButton(title: "Continue", leadsOn: true, action: leaveTrying).padding(.top, 20).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 10)
        .column()
    }

    private func leaveTrying() { go(model.isAuthorized ? .choose : .access) }

    private var access: some View {
        OnboardingPage(title: "Let Fence do its job", subtitle: "Next, iOS asks if Fence may use Screen Time.", sheetTop: $sheetTop, risesFrom: forward ? stageHeight : nil, back: nil) {
            VStack(alignment: .leading, spacing: 20) {
                reason("hand.raised.fill", "Blocks the apps and websites you pick").arrives(0)
                reason("lock.fill", "Stops apps being deleted while a block is locked").arrives(1)
                reason("eye.slash.fill", "Never learns which apps you pick").arrives(2)
            }
            .card(padding: 20)
        } footer: {
            VStack(spacing: 10) {
                if let problem {
                    Label(problem, systemImage: "exclamationmark.circle.fill").font(.subheadline).foregroundStyle(.red).padding(.bottom, 4)
                    BigButton(title: "Set up later", prominent: false) { model.finishOnboarding() }
                }
                BigButton(title: problem == nil ? "Continue" : "Try again", leadsOn: problem == nil, action: askForAccess).disabled(asking)
            }
        }
    }

    private func reason(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 14) {
            IconTile(symbol: symbol, color: Palette.accentSolid, size: 40)
            Text(title).font(.rounded(.headline, .semibold)).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var choose: some View {
        OnboardingPage(title: "What takes your time?", sheetTop: $sheetTop, risesFrom: forward && cameFromTrying ? stageHeight : nil, back: { go(.tryIt) }) {
            VStack(spacing: 14) {
                Button { picking = true } label: {
                    HStack(spacing: 14) {
                        IconTile(symbol: "square.grid.2x2.fill", color: Palette.accentSolid, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apps").font(.rounded(.headline, .semibold))
                            Text(picked).font(.subheadline).foregroundStyle(.secondary)
                            if let tooMuch = block.tooManyPicked { Text(tooMuch).font(.footnote).foregroundStyle(.red) }
                        }
                        Spacer()
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .card(padding: 16)
                .arrives(0)
                RowsCard(inset: 78) {
                    HStack(spacing: 14) {
                        IconTile(symbol: "globe", color: Palette.accentSolid, size: 48)
                        VStack(alignment: .leading, spacing: 4) {
                            SiteField(entry: $entry) { addSite() }
                            if let tooMany = block.tooManySites { Text(tooMany).font(.footnote).foregroundStyle(.red) }
                        }
                    }
                    .padding(16)
                    ForEach(block.sites.reversed(), id: \.self) { site in siteRow(site) }
                }
                .arrives(1)
            }
        } footer: {
            BigButton(title: "Continue", leadsOn: true, action: chosenAll).disabled((block.isEmpty && entry.text.isEmpty) || block.tooMuch != nil)
        }
    }

    private func siteRow(_ site: String) -> some View {
        HStack {
            Text(site).lineLimit(1).truncationMode(.middle)
            Spacer()
            Button { withAnimation(.smooth(duration: 0.3)) { block.sites.removeAll { $0 == site } } } label: {
                Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.tertiary).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Remove \(site)")
        }
        .padding(.leading, 78).padding(.trailing, 6)
    }

    private var lock: some View {
        OnboardingPage(title: "How strong?", sheetTop: Binding(get: { sheetTop }, set: { if page != .done { sheetTop = $0 } }), drop: stageHeight - sheetTop, isGone: isUp, back: { go(.choose) }) {
            VStack(spacing: 14) {
                VStack(spacing: 14) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: largeType ? 1 : 2), spacing: 10) {
                        ForEach(Array([LockMethod.duration, .untilTime, .typing, .place].enumerated()), id: \.element) { index, method in
                            LockTile(method: method, isOn: block.lock.method == method) { choose(method) }.arrives(index)
                        }
                    }
                    if [.duration, .untilTime].contains(block.lock.method) { LockSetting(lock: $block.lock).transition(.opacity) }
                    if let place = block.schedule.place { placeRow(place).transition(.opacity) }
                    Text(lockDetail).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).contentTransition(.opacity)
                }
                .card()
                Label("While it’s locked, apps can’t be deleted or installed, and the clock can’t be changed.", systemImage: "lock.shield.fill")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .arrives(4)
            }
            .disabled(isUp)
        } footer: {
            // Locked to a place Fence can't see would mean locked for good.
            if !isBlind { LockButton(title: block.lockTitle, next: "Continue", leadsOn: true, lock: putUp, covered: { isUp = true }, leaving: finish) }
            else if PlaceWatcher.shared.canAsk { BigButton(title: "Continue", leadsOn: true) { Task { await PlaceWatcher.shared.ask() } } }
            else { BigButton(title: "Open Settings", action: PlaceWatcher.openSettings) }
        }
    }

    private func placeRow(_ place: Place) -> some View {
        Button { choosingPlace = true } label: {
            VStack(spacing: 0) {
                PlaceMap(place: place, height: 116)
                HStack { Text(place.title).font(.body.weight(.medium)); Spacer(); Text("Change").foregroundStyle(Palette.accent) }.padding(.horizontal, 14).frame(minHeight: 44)
            }
            .background(Palette.well)
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }

    private var finished: some View {
        OnboardingPage(title: waitsForPlace == nil ? "The fence is up" : "You’re all set",
                       subtitle: waitsForPlace.map { "It goes up when you get to \($0.title)." },
                       sheetTop: $sheetTop, risesFrom: stageHeight, showsMoreSky: true, back: nil) {
            RowsCard {
                fact(BlockIcon(symbol: block.symbol, color: block.tint.color), block.name, model.block(block.id).map { model.summary($0).text })
                fact(IconTile(symbol: "square.stack.fill", color: .pink, size: 42), chosen.title, chosen.detail)
            }
        } footer: {
            BigButton(title: "Done") { model.finishOnboarding() }
        }
    }

    private func fact(_ icon: some View, _ title: String, _ detail: String?) -> some View {
        HStack(spacing: 14) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.rounded(.headline, .semibold))
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            }
        }
        .cardRow()
        .accessibilityElement(children: .combine)
    }

    private var chosen: (title: String, detail: String?) {
        let count = block.sites.count + block.selection.webDomainTokens.count
        let websites = count == 0 ? nil : count == block.sites.count && count < 3 ? block.sites.joined(separator: ", ") : "\(count) website\(count == 1 ? "" : "s")"
        guard let apps = pickedCount else { return (websites ?? "Nothing yet", nil) }
        return (apps, websites.map { "And \($0)" })
    }

    // MARK: Actions

    private var picked: String { pickedCount ?? (block.blocksOnlySites ? "None yet, so apps stay open" : "Choose apps and categories") }

    private func chosenAll() {
        guard addSite(), !block.isEmpty, block.tooMuch == nil else { return Haptics.shared.refuse() }
        go(.lock)
    }

    @discardableResult private func addSite() -> Bool { withAnimation(.smooth(duration: 0.3)) { entry.add(to: &block.sites) } }

    private var pickedCount: String? {
        let apps = block.selection.applicationTokens.count, categories = block.selection.categoryTokens.count
        let parts = [apps > 0 ? "\(apps) app\(apps == 1 ? "" : "s")" : nil, categories > 0 ? "\(categories) categor\(categories == 1 ? "y" : "ies")" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " and ")
    }

    private func askForAccess() {
        guard !asking else { return }
        guard !model.isAuthorized else { return go(.choose) }
        asking = true
        Task {
            do { try await model.requestAuthorization(); problem = nil; Haptics.shared.success(); go(.choose) } catch { problem = error.permissionAdvice }
            asking = false
        }
    }

    private func choose(_ method: LockMethod) {
        Haptics.shared.tap()
        guard method != .place else { return choosingPlace = true }
        withAnimation(.smooth(duration: 0.3)) { block.lock.method = method; block.schedule = .always }
    }

    private var lockDetail: String {
        guard block.lock.method == .place, let place = block.schedule.place else {
            return block.lock.method == .typing ? "Type a long code to switch it off." : "Until then, no way to switch it off."
        }
        guard !isBlind else { return "Fence can’t see where you are. It needs Location set to Always, with Precise Location on." }
        return "It’s on whenever you’re at \(place.title), and can’t be switched off while you’re there."
    }

    private var isBlind: Bool { block.lock.method == .place && !model.canSeePlaces }

    private var waitsForPlace: Place? {
        guard let saved = model.block(block.id), !saved.isActive(at: model.now) else { return nil }
        return saved.schedule.place
    }

    private func putUp() -> LockWords {
        model.putUpFirstFence(block)
        return (model.block(block.id) ?? block).lockWords(at: .now)
    }

    private func finish() {
        Task {
            try? await Task.sleep(for: .seconds(0.2))
            ripple += 1
            try? await Task.sleep(for: .seconds(0.7))
            withAnimation(.easeInOut(duration: 0.45)) { page = .done }
        }
    }
}

private struct Turned: ViewModifier {
    let x: CGFloat
    let gone: Double
    func body(content: Content) -> some View { content.offset(x: x).opacity(1 - gone).blur(radius: 5 * gone) }
}

// MARK: - Parts

private struct OnboardingPage<Content: View, Footer: View>: View {
    let title: String
    var subtitle: String?
    @Binding var sheetTop: CGFloat
    var drop: CGFloat = 0
    var isGone = false
    var risesFrom: CGFloat?
    var showsMoreSky = false
    let back: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @State private var hasRisen = false

    private var rise: CGFloat {
        guard let risesFrom, !hasRisen, !reduceMotion else { return 0 }
        return max(0, risesFrom + 40 - sheetTop)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(title: title, subtitle: subtitle, back: back).opacity(isGone ? 0 : 1).column()
            if showsMoreSky, !largeType { Color.clear.containerRelativeFrame(.vertical) { height, _ in height * 0.24 } }
            ScrollView {
                content.padding(.horizontal, Metrics.side).padding(.vertical, 20).column()
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity)
            .offset(y: reduceMotion ? 0 : (isGone ? max(0, drop) : 0) + rise)
            .onAppear { withAnimation(FenceStage.glide(reduceMotion)) { hasRisen = true } }
            .opacity(isGone ? 0 : 1)
            .animation(FenceStage.glide(reduceMotion), value: isGone)
            .safeAreaBar(edge: .bottom) { footer.padding(.horizontal, 20).padding(.bottom, 10).padding(.top, 8).column() }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { sheetTop = $0 }
        }
    }
}

private struct PageTitle: View {
    let title: String
    let subtitle: String?
    let back: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let back { RoundButton(symbol: "chevron.backward", label: "Back", action: back) } else { Color.clear.frame(height: 44) }
            Text(title).font(.rounded(.largeTitle, .bold)).padding(.top, 10).accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.9)).padding(.trailing, 104) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .contentTransition(.opacity)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.3), radius: 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Without a subtitle, Lumi still needs room over the sheet's edge.
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, subtitle == nil ? 82 : 24)
    }
}

private struct LockTile: View {
    let method: LockMethod
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: method.symbol).font(.title3.weight(.semibold)).foregroundStyle(isOn ? .white : Palette.accent).frame(height: 24).symbolEffect(.bounce, value: isOn)
                Text(method == .place ? "At a place" : method.title).font(.rounded(.subheadline, .semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .foregroundStyle(isOn ? .white : .primary)
            .background(isOn ? AnyShapeStyle(Palette.accentSolid.gradient) : AnyShapeStyle(Palette.well), in: .rect(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct LockSetting: View {
    @Binding var lock: BlockLock

    var body: some View {
        HStack {
            if lock.method == .untilTime {
                Text("Locked until")
                Spacer()
                DatePicker("Locked until", selection: Binding(get: { lock.untilTime.date(on: .now) }, set: { lock.untilTime = TimeOfDay(date: $0) }), displayedComponents: .hourAndMinute).labelsHidden()
            } else {
                Text("Locked for")
                Spacer()
                Picker("Locked for", selection: $lock.duration) { ForEach(BlockLock.durations, id: \.self) { Text(BlockLock.name($0)).tag($0) } }
            }
        }
        .frame(minHeight: 44)
        .tint(Palette.accentSolid)
    }
}
