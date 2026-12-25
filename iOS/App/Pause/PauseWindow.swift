import SwiftUI

/// A window of its own, since a cover can't appear while a sheet is open.
@MainActor
final class PauseWindow {
    static let shared = PauseWindow()
    private var window: UIWindow?

    func show(_ request: PauseRequest, model: AppModel) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        window?.isHidden = true
        scene.keyWindow?.endEditing(true)
        let next = UIWindow(windowScene: scene)
        next.rootViewController = UIHostingController(rootView: PauseView(request: request) { model.pause = nil }.environment(model))
        next.windowLevel = .normal + 1
        next.tintColor = UIColor(Palette.accentSolid)
        next.accessibilityViewIsModal = true
        next.alpha = 0
        next.makeKeyAndVisible()
        UIView.animate(withDuration: 0.3) { next.alpha = 1 }
        window = next
    }

    func hide() {
        guard let old = window else { return }
        window = nil
        old.endEditing(true)
        UIView.animate(withDuration: 0.35) { old.alpha = 0 } completion: { _ in old.isHidden = true }
    }
}
