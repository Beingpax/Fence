import SwiftUI

struct BlockRow: View {
    @Environment(AppModel.self) private var model
    let block: FenceBlock
    let edit: () -> Void

    var body: some View {
        let summary = model.summary(block), isLocked = summary.kind == .locked
        HStack(spacing: 14) {
            Button(action: edit) {
                HStack(spacing: 14) {
                    BlockIcon(block)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(block.name).font(.rounded(.headline, .semibold)).foregroundStyle(.primary)
                        Text(isLocked ? summary.besideLock : summary.text).font(.subheadline).foregroundStyle(.secondary).contentTransition(.opacity)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("Opens the block")
            if isLocked {
                Button { model.askToTurnOff(block) } label: {
                    Image(systemName: "lock.fill").font(.title2).foregroundStyle(Palette.accent).frame(width: 52, height: 44)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("\(block.name) is locked")
                .accessibilityHint("Shows what it takes to switch it off")
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Toggle(block.name, isOn: Binding(
                    get: { block.isOn },
                    set: { $0 ? model.askToTurnOn(block) : model.askToTurnOff(block) }
                ))
                .labelsHidden()
                .tint(Palette.positive)
                .disabled(block.isEmpty || !model.isAuthorized)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.35), value: isLocked)
        .cardRow()
        .background(Palette.card)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: Metrics.cardRadius, style: .continuous))
        .contextMenu {
            Button("Edit", systemImage: "pencil", action: edit)
            Button("Delete", systemImage: "trash", role: .destructive) { model.delete(block.id) }
                .disabled(block.isLocked(at: model.now))
        }
    }
}
