import SwiftUI

struct ChoiceRow: View {
    let symbol: String
    let color: Color
    let title: String
    var detail: String?
    let isOn: Bool
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button { Haptics.shared.tap(); action() } label: {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(.white.opacity(0.22)) : AnyShapeStyle(color.gradient))
                    .frame(width: 40, height: 40)
                    .overlay { Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white) }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.rounded(.headline, .semibold))
                    if isOn, let detail { Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.title2)
                    .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.tertiary)).contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(isOn ? Color.white : .primary)
            .frame(minHeight: 44)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowBackground(Rectangle().fill(isOn ? AnyShapeStyle(Palette.accentSolid.gradient) : AnyShapeStyle(Palette.card)))
        .listRowSeparator(isOn ? .hidden : .automatic)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
