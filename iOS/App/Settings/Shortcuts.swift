import AppIntents
import Foundation

struct StartBlockIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Block"
    static let description = IntentDescription("Switches on one of your blocks, with its lock.")

    @Parameter(title: "Block") var block: BlockEntity

    static var parameterSummary: some ParameterSummary { Summary("Start \(\.$block)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        model.refresh()
        guard model.isAuthorized else { return .result(dialog: "Open Fence and turn on Screen Time access first.") }
        guard let found = model.block(block.id) else { return .result(dialog: "That block isn’t there any more.") }
        guard !found.isEmpty else { return .result(dialog: "“\(found.name)” has nothing to block yet.") }
        guard found.schedule.place == nil || model.canSeePlaces else { return .result(dialog: "Open Fence and turn on Location first.") }
        model.turnOn(found.id)
        let summary = model.block(found.id).map(model.summary) ?? BlockSummary(text: "On", kind: .on)
        return .result(dialog: "“\(found.name)” is on. \(summary.text).")
    }
}

struct BlockEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Block"
    static let defaultQuery = BlockQuery()

    let id: UUID
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct BlockQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [BlockEntity] { all().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [BlockEntity] { all() }
    private func all() -> [BlockEntity] { (FenceState.load()?.blocks ?? []).map { BlockEntity(id: $0.id, name: $0.name) } }
}

struct FenceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartBlockIntent(), phrases: ["Start \(\.$block) in \(.applicationName)", "Start a block in \(.applicationName)"],
                    shortTitle: "Start Block", systemImageName: "lock.shield.fill")
    }
}
