import ManagedSettings
import UserNotifications

final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, target: .app(application), completionHandler)
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, target: .site(webDomain), completionHandler)
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, target: ShownShield.target(in: category), completionHandler)
    }

    private func respond(to action: ShieldAction, target: ReachTarget, _ complete: @escaping (ShieldActionResponse) -> Void) {
        switch action {
        case .primaryButtonPressed:
            Journal.append(JournalEntry(target: target, outcome: .closed))
            cheer()
            complete(.close)
        default:
            PendingReach(target: target).save()
            complete(.openParentalControlsApp)
        }
    }

    private func cheer() {
        guard Preference.isOn(Preference.notificationsKey) else { return }
        let line = Self.lines.randomElement() ?? Self.lines[0]
        let content = UNMutableNotificationContent()
        content.title = line.0
        content.body = line.1
        content.interruptionLevel = .active
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "cheer", content: content, trigger: nil))
    }

    private static let lines = [
        ("Good call.", "Easier to leave now than ten minutes in."),
        ("Nice one.", "You moved on before it pulled you in."),
        ("All good.", "Carry on with what you were doing."),
        ("That’s some time back.", "Use it however you like."),
    ]
}
