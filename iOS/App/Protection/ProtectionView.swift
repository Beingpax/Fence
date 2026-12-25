@preconcurrency import FamilyControls
import SwiftUI

struct ProtectionView: View {
    @Environment(AppModel.self) private var model

    private var isHolding: Bool { !model.held.isEmpty }

    var body: some View {
        SkyPage(title: title, line: line, mood: model.isAuthorized ? isHolding ? .proud : .idle : .worried) { EmptyView() } content: {
            if !model.isAuthorized { PermissionCard() }
            RowsCard {
                ForEach(Guardrail.allCases) { rail in
                    Toggle(isOn: Binding(get: { model.state.guardrails.contains(rail) }, set: { model.set(rail, $0) })) {
                        HStack(spacing: 14) {
                            IconTile(symbol: rail.symbol, color: model.state.guardrails.contains(rail) ? Palette.accentSolid : .gray, size: 42)
                            Text(rail.title).font(.rounded(.headline, .semibold))
                        }
                    }
                    .tint(Palette.positive)
                    .disabled(!model.canChange(rail))
                    .accessibilityHint(rail.detail)
                    .cardRow()
                }
            }
        }
    }

    private var title: String { model.isAuthorized ? isHolding ? "Holding" : "Ready" : "Fence needs you" }

    private var line: String {
        guard model.isAuthorized else { return "Screen Time access is off." }
        return isHolding ? model.state.heldUntil(at: model.now, seesPlaces: model.canSeePlaces) : "Starts when you lock a block."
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
