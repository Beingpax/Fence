import SwiftUI

struct SkyPage<Corner: View, Content: View>: View {
    var eyebrow: String?
    let title: String
    let line: String
    let mood: MascotMood
    @ViewBuilder let corner: Corner
    @ViewBuilder let content: Content

    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType

    private static var lumiHeight: CGFloat { MascotView.cardEdgeOffset(pointScale: 1) - 7 }

    var body: some View {
        GeometryReader { space in
            ScrollView {
                SkyLayout(height: space.size.height, safeTop: space.safeAreaInsets.top) {
                    sky(space.safeAreaInsets.top)
                    header
                    sheet
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.page)
    }

    private func sky(_ safeTop: CGFloat) -> some View {
        LandscapePhoto(landscape: Landscape(at: model.now))
            .overlay { LinearGradient(colors: [.black.opacity(0.58), .black.opacity(0.5), .black.opacity(0.08)], startPoint: .top, endPoint: .bottom) }
            .visualEffect { view, space in
                let pull = space.frame(in: .scrollView).minY + safeTop
                return view.scaleEffect(1 + max(0, pull) / max(1, space.size.height), anchor: .top).offset(y: -pull)
            }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let eyebrow { Text(eyebrow).font(.subheadline.weight(.semibold)).opacity(0.95) }
                    Text(title).font(.rounded(.largeTitle, .bold)).contentTransition(.opacity).accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                corner
            }
            Text(line).font(.title3.weight(.medium)).opacity(0.95).contentTransition(.opacity)
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.3), radius: 8, y: 1)
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, largeType ? 24 : Self.lumiHeight + 8)
        .column()
        .animation(.smooth(duration: 0.35), value: title)
        .animation(.smooth(duration: 0.35), value: line)
    }

    private var sheet: some View {
        VStack(spacing: 12) { content }
            .padding(.horizontal, Metrics.side)
            .padding(.top, 24)
            .padding(.bottom, 16)
            .column()
            .frame(maxHeight: .infinity, alignment: .top)
            .background { UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous).fill(Palette.page) }
            .lumiLooksOver(mood)
    }
}

private struct SkyLayout: Layout {
    let height: CGFloat
    let safeTop: CGFloat

    private func measure(_ width: CGFloat, _ subviews: Subviews) -> (top: CGFloat, total: CGFloat) {
        let ask = ProposedViewSize(width: width, height: nil)
        let words = subviews[1].sizeThatFits(ask).height, sheet = subviews[2].sizeThatFits(ask).height
        let top = max(words, height * 0.36, min(height - sheet, height * 0.5))
        return (top, max(height, top + sheet))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        return CGSize(width: width, height: measure(width, subviews).total)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (top, total) = measure(bounds.width, subviews)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY - safeTop), proposal: .init(width: bounds.width, height: safeTop + top + 60))
        subviews[1].place(at: bounds.origin, proposal: .init(width: bounds.width, height: nil))
        subviews[2].place(at: CGPoint(x: bounds.minX, y: bounds.minY + top), proposal: .init(width: bounds.width, height: total - top))
    }
}
