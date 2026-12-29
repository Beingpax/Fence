@preconcurrency import FamilyControls
import SwiftUI

struct ProtectionView: View {
    @Environment(AppModel.self) private var model
    @State private var choosing: LockEditor.Part?

    private var lock: FenceLock { model.state.lock }
    private var isLocked: Bool { model.isAuthorized && model.isLocked }

    var body: some View {
        let words = model.isAuthorized ? model.state.protectionWords(at: model.now, seesPlaces: model.canSeePlaces) : (title: "Fence needs you", line: "Screen Time access is off.")
        SkyPage(title: words.title, line: words.line, mood: model.isAuthorized ? isLocked ? .proud : .idle : .worried) { EmptyView() } content: {
            if !model.isAuthorized { PermissionCard() }
            RowsCard {
                row(.when, lock.when.symbol, lock.when.color, "When it’s locked", lock.when == .schedule ? lock.windows.summary ?? lock.when.title : lock.when.title)
                row(.wayOut, lock.wayOut.symbol, lock.wayOut.color, "How you get out", lock.wayOut.title)
                row(.rails, "lock.shield.fill", Palette.accentSolid, "While it’s locked", model.state.guardrails.summary)
            }
            .disabled(!model.isAuthorized)
            if isLocked, model.state.hold(at: model.now)?.takesCode == true {
                BigButton(title: "Unlock", prominent: false) { model.unlocking = .fence }
            } else if lock.when == .byHand, model.canChangeLock {
                BigButton(title: "Lock now") { model.locking = .fence }.disabled(!model.isAuthorized)
            }
        }
        .sheet(item: $choosing) { LockEditor(lock: lock, rails: model.state.guardrails, opensAt: $0).environment(model) }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "debugSheet") == "protect" { choosing = .when } }
        #endif
    }

    private func row(_ part: LockEditor.Part, _ symbol: String, _ color: Color, _ title: String, _ value: String) -> some View {
        Button { choosing = part } label: {
            HStack(spacing: 14) {
                IconTile(symbol: symbol, color: color, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.rounded(.headline, .semibold)).foregroundStyle(.primary)
                    Text(value).font(.subheadline).foregroundStyle(.secondary).contentTransition(.opacity)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .cardRow()
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
    }
}

extension Error {
    @MainActor var permissionAdvice: String {
        switch self as? FamilyControlsError {
        case .authorizationCanceled: "That was cancelled. Try again when you’re ready."
        case .networkError: "You need to be online for this. Check your connection and try again."
        case .restricted: "This \(Device.name) is managed by someone else, so Fence can’t be allowed here."
        case .authorizationConflict: "Another app already manages Screen Time here. Turn it off in Settings first."
        case .authenticationMethodUnavailable: "Set a passcode on this \(Device.name) first, then try again."
        case .invalidAccountType: "This Apple Account can’t allow it. Sign in to iCloud with your own account."
        default: "That didn’t work. Try again, or allow Fence in Settings under Screen Time."
        }
    }
}
