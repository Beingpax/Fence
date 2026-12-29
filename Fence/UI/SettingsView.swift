import SwiftUI

/// Settings, as a pane in the main window rather than a separate window.
///
/// Laid out like VoiceInk's settings: titled groups of rows on frosted cards, rows about
/// 38 pt tall, small system switches and small glass buttons, thin dividers inset from the
/// leading edge. Explanations live in hover tooltips.
/// Permissions only appear while one still needs the person; once all are allowed, the
/// group goes away.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var showsMascotGallery = false
    @AppStorage(MascotCharacter.storageKey) private var mascot = MascotCharacter.lumi

    var body: some View {
        PageScaffold("Settings") {
            if needsAttention { attention }
            general
            appearance
            nudges
            previews
            howItWorks
            setup
        }
        .onAppear { model.refreshSystemState() }
        .sheet(isPresented: $showsMascotGallery) { MascotGallery() }
    }

    // MARK: Permissions

    private var backgroundNeedsAttention: Bool {
        !model.backgroundBlockingAllowed || model.backgroundServiceOffline
    }

    private var needsAttention: Bool {
        backgroundNeedsAttention || model.browserAccessNeedsAttention || model.launchAtLoginNeedsApproval
    }

    /// Only the permissions that still need doing. Allowed ones aren't listed at all.
    private var attention: some View {
        SettingsGroup("Needs your attention") {
            if backgroundNeedsAttention {
                permissionRow(.backgroundBlocking, symbol: "bolt.horizontal.fill")
            }
            if model.browserAccessNeedsAttention {
                if backgroundNeedsAttention { GroupDivider() }
                permissionRow(.browserAccess, symbol: "safari.fill")
            }
            if model.launchAtLoginNeedsApproval {
                if backgroundNeedsAttention || model.browserAccessNeedsAttention { GroupDivider() }
                permissionRow(.openAtLogin, symbol: "power")
            }
        }
    }

    private func permissionRow(_ permission: BlockingPermissionRow.Permission, symbol: String) -> some View {
        let feedback = BlockingPermissionRow.feedback(for: permission, model: model)
        return SettingsRow(
            BlockingPermissionRow.title(for: permission),
            detail: feedback.detail,
            icon: symbol
        ) {
            if let action = feedback.action {
                Button(action.title, action: action.perform)
                    .buttonStyle(.fenceProminent)
                    .controlSize(.small)
            }
        }
    }

    // MARK: Groups

    /// Only Open at login lives here. The Dock icon has no setting: Fence is in the Dock while
    /// a window is open and in the menu bar otherwise (27 Nov 2026, the user's call). While
    /// Open at login still needs approval, the row moves to "Needs your attention" and this
    /// group is left out.
    @ViewBuilder
    private var general: some View {
        if !model.launchAtLoginNeedsApproval {
            SettingsGroup("General") {
                SettingsRow("Open Fence at login", help: "Your blocks are ready the moment you sign in.") {
                    MiniSwitch(isOn: Binding(
                        get: { model.launchAtLoginEnabled },
                        set: { model.setLaunchAtLogin($0) }
                    ))
                }
            }
        }
    }

    private var appearance: some View {
        SettingsGroup("Appearance") {
            SettingsRow("Mascot", help: "Who peeks over your nudges and keeps the Dashboard company.") {
                HStack(spacing: 10) {
                    ForEach(MascotCharacter.allCases) { character in
                        MascotChoice(character: character, isSelected: character == mascot) { mascot = character }
                    }
                }
                .padding(.vertical, 5)
            }
        }
    }

    private var nudges: some View {
        @Bindable var model = model
        return SettingsGroup("Nudges") {
            SettingsRow("Show nudges", help: "A quiet card when a window title looks like a feed, such as Shorts or Reels.") {
                MiniSwitch(isOn: $model.showNudges)
            }
            GroupDivider()
            SettingsRow("Sounds", help: "A soft chime when Fence pauses you, and a bright one when you turn back.") {
                MiniSwitch(isOn: $model.playNudgeSounds)
            }
        }
    }

    private var previews: some View {
        SettingsGroup("Previews") {
            SettingsRow("The pause", help: "One breath, then what pulled you. The same every time.") {
                Button("Show") { model.previewPause() }
                    .controlSize(.small)
            }
            GroupDivider()
            SettingsRow("Heads-up", help: "The card before the pause: close it within ten seconds and there's no pause.") {
                Button("Show") { model.previewWarning() }
                    .controlSize(.small)
            }
            GroupDivider()
            SettingsRow("Turning back", help: "What Fence does when you walk away.") {
                Button("Show") { model.previewReward() }
                    .controlSize(.small)
            }
            GroupDivider()
            SettingsRow("Drift hint", help: "The quiet card for mild drift. It never escalates.") {
                Button("Show") { model.previewHint() }
                    .controlSize(.small)
            }
            GroupDivider()
            SettingsRow("\(Mascot.name)’s gallery", help: "Every place \(Mascot.name) appears, with the words and the mood they call for.") {
                Button("Open") { showsMascotGallery = true }
                    .controlSize(.small)
            }
            GroupDivider()
            SettingsRow("\(Mascot.name)’s moods", help: "Every one of \(Mascot.name)’s moods on the real nudge card, one after another.") {
                Button("Play") { model.previewMoods() }
                    .controlSize(.small)
            }
        }
    }

    private var howItWorks: some View {
        SettingsGroup("How blocking works") {
            StepRow(number: 1, title: "A heads-up",
                    detail: "A site, a page or an app on an active block comes up, and a card gives you ten seconds to close it yourself.")
            GroupDivider()
            StepRow(number: 2, title: "You pause",
                    detail: "Still open after ten seconds? The screen pauses for one breath, the same every time.")
            GroupDivider()
            StepRow(number: 3, title: "You name it",
                    detail: "Pick what pulled you, then close it: nothing to write. The tab closes or the app quits, and Fence cheers.")
            GroupDivider()
            StepRow(number: 4, title: "Need it anyway?",
                    detail: "Pick “I need it”, say why in \(UrgeReason.needed.minimumWords) words and get 2 or 5 minutes after a \(AccessPlan.waitSeconds)-second wait. The rest of the block stays on.")
        }
    }

    private var setup: some View {
        SettingsGroup("Setup") {
            SettingsRow("First-time setup", help: "Walk through choosing distractions, permissions and your first block again.") {
                Button("Open Setup…", action: model.presentOnboarding)
                    .controlSize(.small)
            }
            GroupDivider()
            SettingsRow(
                "Uninstall Fence",
                help: model.canQuitApp
                    ? "Quit Fence and select it in Finder for removal."
                    : "During a running block or lock, Fence puts itself back if it’s moved to the Trash."
            ) {
                Button("Prepare to Uninstall…", action: model.requestUninstall)
                    .controlSize(.small)
                    .disabled(!model.canQuitApp)
            }
        }
    }
}

// MARK: - Layout

/// Row and card spacing, after VoiceInk's settings.
private enum SettingsMetrics {
    /// Between a group's title and its card.
    static let headerGap: CGFloat = 8
    /// Inside a row.
    static let rowLeading: CGFloat = 14
    static let rowTrailing: CGFloat = 10
    static let rowVertical: CGFloat = 7
    static let rowMinHeight: CGFloat = 38
    static let cardRadius: CGFloat = 20
}

// MARK: - Pieces

/// A titled group: a short heading above a rounded card of rows.
private struct SettingsGroup<Content: View>: View {
    let title: String
    let content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.headerGap) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 4)
                .frame(minHeight: 22)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                content()
            }
            .font(.body)
            .buttonStyle(.fenceSoft)
            .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
            .paperCard(radius: SettingsMetrics.cardRadius)
        }
    }
}

/// One row: a title on the left, its control on the right. The optional detail line is
/// only for things that need doing; anything else explanatory goes in `help`, on hover.
private struct SettingsRow<Trailing: View>: View {
    let title: String
    let detail: String?
    let help: String?
    let icon: String?
    let trailing: () -> Trailing

    init(
        _ title: String,
        detail: String? = nil,
        help: String? = nil,
        icon: String? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.detail = detail
        self.help = help
        self.icon = icon
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if let icon {
                SidebarIconTile(systemName: icon, background: Color(nsColor: .systemOrange), size: 22)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink)
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .help(help ?? "")
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.leading, SettingsMetrics.rowLeading)
        .padding(.trailing, SettingsMetrics.rowTrailing)
        .padding(.vertical, SettingsMetrics.rowVertical)
        .frame(minHeight: SettingsMetrics.rowMinHeight)
    }
}

/// One mascot to pick, looking over the strip with its name.
private struct MascotChoice: View {
    let character: MascotCharacter
    let isSelected: Bool
    let onPick: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private static let pointScale: CGFloat = 0.62
    private static let strip: CGFloat = 26

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: onPick) {
            let edge = MascotView.cardEdgeOffset(pointScale: Self.pointScale)
            ZStack(alignment: .top) {
                Palette.tile
                figure(.body)
                Text(character.name)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.strip)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .padding(.top, edge)
                figure(.hands)
            }
            .frame(width: MascotView.size(pointScale: Self.pointScale).width, height: edge + Self.strip, alignment: .top)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(isSelected ? Palette.accent : Palette.hairline, lineWidth: isSelected ? 2.5 : 1)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(character.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func figure(_ layer: MascotView.Layer) -> some View {
        MascotFigure(mood: .idle, layer: layer, animates: !reduceMotion, start: start,
                     pointScale: Self.pointScale, character: character)
    }
}

/// A numbered step in "How blocking works".
private struct StepRow: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.accentText)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Palette.accentSoft))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, SettingsMetrics.rowLeading)
        .padding(.trailing, SettingsMetrics.rowTrailing)
        .padding(.vertical, SettingsMetrics.rowVertical)
        .frame(minHeight: SettingsMetrics.rowMinHeight)
    }
}

/// A hairline between rows, inset from the leading edge like the system's.
private struct GroupDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1)
            .opacity(0.55)
            .padding(.leading, SettingsMetrics.rowLeading)
    }
}

/// The system switch at VoiceInk's size.
private struct MiniSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
    }
}
