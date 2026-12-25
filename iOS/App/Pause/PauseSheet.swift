import SwiftUI

struct PauseSheet<Content: View>: View {
    let mood: MascotMood
    var lumi: CGFloat = 1.15
    let scheme: ColorScheme
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @State private var height: CGFloat?

    var body: some View {
        ScrollView {
            content
                .padding(.horizontal, 22).padding(.top, 30).padding(.bottom, 22)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
                    if height == nil { height = new } else { withAnimation(.smooth(duration: 0.35)) { height = new } }
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .frame(maxHeight: height ?? .infinity)
        .background(Palette.card)
        .clipShape(.rect(cornerRadius: 40, style: .continuous))
        .foregroundStyle(Color.primary)
        .environment(\.colorScheme, scheme)
        .lumiLooksOver(mood, scale: lumi, x: 34)
        .padding(.top, largeType ? 60 : MascotView.cardEdgeOffset(pointScale: lumi) + 4)
        .padding(.horizontal, -12)
        .padding(.bottom, 8)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(.container, edges: .bottom)
    }
}
