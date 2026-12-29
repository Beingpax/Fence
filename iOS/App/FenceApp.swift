import SwiftUI

/// iOS launches Fence with no window when someone reaches a place, so watching starts here.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AppModel.shared.launched()
        return true
    }
}

@main
struct FenceApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                #if DEBUG
                .onAppear { DebugLaunch.open(model) }
                #endif
        }
        .onChange(of: phase, initial: true) { _, phase in
            switch phase {
            case .active: model.becameActive()
            case .background: model.wentAway()
            default: break
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.hasOnboarded { main } else { OnboardingView().transition(.opacity) }
        }
        .locationAlert(Bindable(model).needsLocation)
        .onChange(of: model.pause, initial: true) { _, request in
            if let request { PauseWindow.shared.show(request, model: model) } else { PauseWindow.shared.hide() }
        }
    }

    private var main: some View {
        @Bindable var model = model
        return TabView(selection: $model.tab) {
            Tab("Today", systemImage: "sun.horizon.fill", value: AppTab.today) { TodayView() }
            Tab("Blocks", systemImage: "square.stack.fill", value: AppTab.blocks) { BlocksView() }
            Tab("Protection", systemImage: "lock.shield.fill", value: AppTab.protection) { ProtectionView() }
            Tab("Journal", systemImage: "book.fill", value: AppTab.journal) { JournalView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(item: $model.locking) { LockSheet($0, lock: model.state.lock).environment(model) }
        .sheet(item: $model.unlocking) { what in UnlockSheet(what, hold: what.block.map(model.hold) ?? model.state.hold(at: model.now)).environment(model) }
        .onOpenURL { url in if let tab = AppTab(rawValue: url.host() ?? "") { model.tab = tab } }
    }
}
