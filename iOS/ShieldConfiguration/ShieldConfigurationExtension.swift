import ManagedSettings
import ManagedSettingsUI
import UIKit

final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        shield(application.token.map(ReachTarget.app), name: application.localizedDisplayName, category: nil)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        shield(application.token.map(ReachTarget.app), name: application.localizedDisplayName, category: category.token)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        shield(webDomain.token.map(ReachTarget.site), name: webDomain.domain, category: nil)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        shield(webDomain.token.map(ReachTarget.site), name: webDomain.domain, category: category.token)
    }

    private func shield(_ target: ReachTarget?, name: String?, category: ActivityCategoryToken?) -> ShieldConfiguration {
        // The token may be missing, as it always is in the simulator.
        if let target { ShownShield(target: target, category: category).save() } else { Shared.remove(ShownShield.file) }
        let visits = target.map { Journal.recentReaches(for: $0) } ?? 0
        let afterAccess = [target, category.map(ReachTarget.category)].contains { $0.map { Journal.accessJustEnded(for: $0, within: 60) } ?? false }
        let copy = ShieldCopy.make(name: name, visits: visits, afterAccess: afterAccess)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterialDark,
            backgroundColor: UIColor(red: 0.05, green: 0.08, blue: 0.15, alpha: 0.72),
            icon: UIImage(named: "Shield\(MascotCharacter.current.filePrefix)\(visits >= 2 && !afterAccess ? "Again" : "")"),
            title: .init(text: copy.title, color: .white),
            subtitle: .init(text: copy.subtitle, color: UIColor.white.withAlphaComponent(0.72)),
            primaryButtonLabel: .init(text: "Close", color: UIColor(red: 0.07, green: 0.09, blue: 0.14, alpha: 1)),
            primaryButtonBackgroundColor: .white,
            secondaryButtonLabel: .init(text: "I want to open it", color: UIColor.white.withAlphaComponent(0.8))
        )
    }
}
