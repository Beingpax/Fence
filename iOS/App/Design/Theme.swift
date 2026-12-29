import SwiftUI
import UIKit

enum Palette {
    static let accentSolid = adaptive(light: 0x3043FF, dark: 0x4252FF)
    static let accent = adaptive(light: 0x3043FF, dark: 0x8E98FF)
    static let positive = Color(uiColor: .systemGreen)
    static let positiveText = adaptive(light: 0x1B7A34, dark: 0x30D158)
    static let page = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let well = Color(uiColor: .tertiarySystemFill)
    static let ink = Color(red: 0.07, green: 0.09, blue: 0.14)

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Metrics {
    static let cardRadius: CGFloat = 26
    static let side: CGFloat = 16
    static let gap: CGFloat = 14
    static let column: CGFloat = 640
}

extension Font {
    static func rounded(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font { .system(style, design: .rounded, weight: weight) }
}

extension BlockTint {
    var color: Color {
        switch self {
        case .indigo: .indigo
        case .blue: .blue
        case .teal: .teal
        case .green: .green
        case .orange: .orange
        case .pink: .pink
        case .purple: .purple
        case .graphite: .gray
        }
    }
}

extension UrgeReason {
    var tint: Color {
        switch self {
        case .habit: .indigo
        case .checking: .pink
        case .waiting: .yellow
        case .rest: .teal
        case .avoiding: .orange
        case .needed: .green
        }
    }
}

// MARK: - Parts

struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 32

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(color.gradient)
            .frame(width: size, height: size)
            .overlay { Image(systemName: symbol).font(.system(size: size * 0.48, weight: .semibold)).foregroundStyle(.white) }
            .accessibilityHidden(true)
    }
}

struct BlockIcon: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 42

    init(_ block: FenceBlock, size: CGFloat = 42) { (symbol, color, self.size) = (block.symbol, block.isOn ? block.tint.color : .gray, size) }
    init(symbol: String, color: Color, size: CGFloat = 42) { (self.symbol, self.color, self.size) = (symbol, color, size) }

    var body: some View {
        Circle().fill(color.gradient).frame(width: size, height: size)
            .overlay { Image(systemName: symbol).font(.system(size: size * 0.45, weight: .semibold)).foregroundStyle(.white) }
            .accessibilityHidden(true)
    }
}

private struct CardStyle: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: .rect(cornerRadius: Metrics.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(.primary.opacity(contrast == .increased ? 0.4 : 0.05), lineWidth: contrast == .increased ? 1 : 0.5)
            }
    }
}

extension View {
    func card(padding: CGFloat = 18) -> some View { modifier(CardStyle(padding: padding)) }

    func column() -> some View { frame(maxWidth: Metrics.column).frame(maxWidth: .infinity) }
}

struct CardTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.rounded(.headline, .semibold)).accessibilityAddTraits(.isHeader)
    }
}

struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct RoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(.circle)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(label)
    }
}

struct BigButton: View {
    let title: String
    var symbol: String?
    var leadsOn = false
    var prominent = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let symbol { Image(systemName: symbol).imageScale(.medium).accessibilityHidden(true) }
                Text(title)
                if leadsOn { Image(systemName: "arrow.forward").imageScale(.medium).accessibilityHidden(true) }
            }
        }
        .buttonStyle(BigButtonStyle(prominent: prominent))
    }
}

struct QuietButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.rounded(.headline, .semibold)).foregroundStyle(Palette.accent).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
    }
}

struct BigButtonStyle: ButtonStyle {
    var prominent = true

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .font(.rounded(.title3, .bold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 58)
            .contentShape(.capsule)
        Group {
            if prominent {
                label.foregroundStyle(isEnabled ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .background(isEnabled ? AnyShapeStyle(Palette.accentSolid.gradient) : AnyShapeStyle(Palette.well), in: .capsule)
            } else {
                label.foregroundStyle(.primary).glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        .opacity(configuration.isPressed ? 0.8 : 1)
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
        .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
        .animation(.easeOut(duration: 0.2), value: isEnabled)
    }
}

struct RowsCard<Content: View>: View {
    var inset: CGFloat = 72
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    row
                    if row.id != rows.last?.id { Divider().padding(.leading, inset) }
                }
            }
        }
        .background(Palette.card)
        .clipShape(.rect(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

extension View {
    func cardRow() -> some View { padding(.horizontal, 16).padding(.vertical, 13).frame(maxWidth: .infinity, minHeight: 58, alignment: .leading) }
}

/// A label and its control, one above the other when the text is very large.
struct SettingLine<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType

    var body: some View {
        let layout = largeType ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout())
        layout {
            Text(title)
            if !largeType { Spacer() }
            control
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .tint(Palette.accent)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                      height: rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.init(width: bounds.width, height: nil))
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .init(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.init(width: width, height: nil))
            let needed = rows[rows.count - 1].items.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].items.isEmpty { rows.append(Row()) }
            let last = rows.count - 1
            rows[last].width = rows[last].items.isEmpty ? size.width : rows[last].width + spacing + size.width
            rows[last].items.append(index)
            rows[last].height = max(rows[last].height, size.height)
        }
        return rows
    }
}
