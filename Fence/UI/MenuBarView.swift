import SwiftUI

/// The menu bar popover: see what's on, flip a block, get to the window.
///
/// Deliberately not a second copy of the app. Anything needing more than a switch lives
/// in the main window, and the popover is built from the same pieces as everything else
/// so it doesn't read as a system menu that wandered in. It never shows warnings:
/// permission problems surface only in the main window.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    /// Takes the popover's place, at the same size, until it's locked or closed.
    @State private var lockRequest: LockRequest?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.snug) {
            header

            Hairline()

            if model.store.blocks.isEmpty {
                emptyState
            } else {
                blockList
            }

            Hairline()

            footer
        }
        .padding(Theme.Space.base)
        .opacity(lockRequest == nil ? 1 : 0)
        // One goes before the other comes, so they never show through each other.
        .animation(.easeOut(duration: 0.12).delay(lockRequest == nil ? 0.1 : 0), value: lockRequest?.id)
        .disabled(lockRequest != nil)
        .overlay {
            if let lockRequest {
                GeometryReader { space in
                    LockPane(request: lockRequest, margin: Theme.Space.base, height: space.size.height) {
                        // Another may have been asked for since this one locked.
                        if self.lockRequest?.id == lockRequest.id { self.lockRequest = nil }
                    }
                }
                .id(lockRequest.id)
                .transition(.asymmetric(
                    insertion: .opacity.animation(.easeOut(duration: 0.18).delay(0.1)),
                    removal: .opacity.animation(.easeOut(duration: 0.12))
                ))
            }
        }
        .animation(.easeOut(duration: 0.18), value: lockRequest?.id)
        .frame(width: Theme.menuWidth)
        .background {
            VisualEffect(surface: .window, blending: .behindWindow).ignoresSafeArea()
        }
        .onAppear { model.refreshSystemState() }
        .onDisappear { lockRequest = nil }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Theme.Space.tight) {
            BlockBadge(symbol: "shield.lefthalf.filled", tint: .indigo, size: 26)
            Text("Fence")
                .font(.system(.title3, design: .rounded).weight(.bold))
            Spacer()
        }
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Content

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Theme.Space.snug) {
            Text("No blocks yet")
                .font(.callout.weight(.semibold))
            Button(action: model.presentNewBlock) {
                Label("Add a block", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.fenceProminent)
        }
        .padding(.vertical, Theme.Space.hair)
    }

    private var blockList: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(model.store.blocks) { block in
                MenuBlockRow(block: block) { lockRequest = $0 }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 2) {
            Button {
                model.openApp()
            } label: {
                Label("Open Fence", systemImage: "macwindow")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.fenceSoft)
            .controlSize(.small)

            Spacer()

            IconButton(symbol: "gearshape.fill", help: "Settings") {
                model.presentMainWindow(section: .settings)
            }

            IconButton(
                symbol: "power",
                help: model.canQuitApp ? "Quit Fence" : "Turn off running blocks and release active locks before quitting Fence",
                tint: model.canQuitApp ? nil : .orange,
                isDisabled: !model.canQuitApp
            ) {
                NSApp.terminate(nil)
            }
        }
    }
}

// MARK: - Block row

/// A compact block row with the switch, matching what the main window shows.
private struct MenuBlockRow: View {
    @Environment(AppModel.self) private var model
    let block: Block
    let onLock: (LockRequest) -> Void

    @State private var isHovering = false

    private var isActive: Bool { model.store.activeBlockIDs.contains(block.id) }
    private var showsLockStatus: Bool { block.isLocked() && !block.requiresUnlockChallenge() }

    var body: some View {
        HStack(spacing: Theme.Space.snug) {
            BlockBadge(symbol: block.symbol, tint: block.tint, size: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(block.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(statusLine)
                    .font(.caption2)
                    .foregroundStyle(showsLockStatus ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
            }

            Spacer(minLength: Theme.Space.tight)

            FenceSwitch(
                isOn: .constant(block.isEnabled),
                isLocked: block.isLocked(),
                action: { toggle(to: $0) }
            )
            .scaleEffect(0.8)
            .frame(width: 42)
            .disabled(block.canStartTimedRun)
        }
        .padding(.horizontal, Theme.Space.tight)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.05) : .clear)
        }
        .onHover { isHovering = $0 }
        .contentShape(Rectangle())
        .onTapGesture { model.presentMainWindow(section: .blocks) }
        .contextMenu {
            TimedBlockActions(block: block, onLock: onLock)
            Button("Open Blocks") { model.presentMainWindow(section: .blocks) }
        }
    }

    private var statusLine: String {
        if showsLockStatus { return block.lockStatus() }
        if isActive { return "Active · \(block.contentsSummary)" }
        return block.scheduleSummary
    }

    private func toggle(to enabled: Bool) {
        if enabled {
            if !model.switchOn(block, ask: onLock) { model.presentMainWindow(section: .blocks) }
            return
        }
        switch model.store.setEnabled(false, for: block.id) {
        case .changed:
            break
        case .needsRandomString:
            model.requestBlockUnlock(id: block.id)
        case .refusedLocked, .needsTimedStart:
            model.presentMainWindow(section: .blocks)
        }
    }
}

private struct TimedBlockActions: View {
    @Environment(AppModel.self) private var model
    let block: Block
    let onLock: (LockRequest) -> Void

    var body: some View {
        if block.canStartTimedRun {
            ForEach([25, 50, 90], id: \.self) { minutes in
                Button("Start for \(minutes) minutes") {
                    model.switchOn(block, minutes: minutes, ask: onLock)
                }
            }
        }
    }
}
