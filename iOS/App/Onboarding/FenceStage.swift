import SwiftUI

struct FenceStage: View {
    enum Spot: Equatable {
        case open
        case dock
        case fence(height: CGFloat, size: CGFloat)
        case sheet
    }

    let landscape: Landscape
    let mood: MascotMood
    let spot: Spot
    let sheetTop: CGFloat
    let dock: CGRect
    let isUp: Bool
    let hasArrived: Bool
    let ripple: Int
    @Binding var height: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType

    private static let scale: CGFloat = 1.7
    private static let resting: CGFloat = 26

    var body: some View {
        GeometryReader { space in
            let size = space.size
            let lumi = MascotView.size(pointScale: Self.scale), edge = MascotView.cardEdgeOffset(pointScale: Self.scale)
            let place = layout(in: size)
            ZStack(alignment: .topLeading) {
                LandscapePhoto(landscape: landscape).frame(width: size.width + 40, height: size.height + 40)
                    .ripples(from: UnitPoint(x: 0.5, y: 0.86), trigger: ripple).offset(x: -20, y: -20)
                LinearGradient(stops: [.init(color: .black.opacity(0.52), location: 0), .init(color: .black.opacity(0.34), location: 0.28), .init(color: .black.opacity(0.06), location: 0.5)], startPoint: .top, endPoint: .bottom)
                    .opacity(spot == .open ? 0.3 : 1)
                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .black.opacity(0.62), location: 0.62), .init(color: .black.opacity(0.76), location: 1)], startPoint: .top, endPoint: .bottom)
                    .opacity(spot == .open ? 1 : 0)
                lumiLayer(.body, place, lumi, edge)
                RoundedRectangle(cornerRadius: 34, style: .continuous).fill(.ultraThinMaterial)
                    .frame(width: place.dock.width, height: place.dock.height).offset(x: place.dock.minX, y: place.dock.minY)
                PicketFence(isUp: fenceIsUp, light: landscape.light.onWhite, height: place.fence, restingHeight: Self.resting)
                    .frame(width: size.width)
                    .offset(y: size.height - place.fence + (place.showsFence && (hasArrived || reduceMotion) ? 0 : Self.resting + 12))
                UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous)
                    .fill(Palette.page)
                    .frame(width: size.width, height: size.height + 60)
                    .offset(y: place.sheet)
                lumiLayer(.hands, place, lumi, edge)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .onChange(of: size.height, initial: true) { height = size.height }
            .animation(Self.glide(reduceMotion), value: spot)
            .animation(Self.glide(reduceMotion), value: isUp)
            .animation(Self.glide(reduceMotion), value: sheetTop)
            .animation(Self.glide(reduceMotion), value: dock)
            .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.9, bounce: 0.34).delay(0.2), value: hasArrived)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func glide(_ reduceMotion: Bool) -> Animation { reduceMotion ? .easeOut(duration: 0.25) : .spring(duration: 0.72, bounce: 0.2) }

    private var fenceIsUp: Bool {
        guard hasArrived else { return false }
        if case .fence = spot { return true }
        return isUp
    }

    private struct Layout {
        var fence: CGFloat = 250, showsFence = true
        var sheet: CGFloat, dock: CGRect, lumiX: CGFloat, lumiEdge: CGFloat, lumiSize: CGFloat
        var lumiDepth: CGFloat?
    }

    private func layout(in size: CGSize) -> Layout {
        let below = size.height + 40
        var shelf = dock == .zero ? CGRect(x: 16, y: size.height - 134, width: size.width - 32, height: 96) : dock
        let shelfEdge = shelf.minY
        if spot != .dock { shelf.origin.y = below }
        switch spot {
        case .open:
            return Layout(showsFence: false, sheet: below, dock: shelf, lumiX: size.width * 0.42, lumiEdge: below + 200, lumiSize: 0.76)
        case .dock:
            return Layout(showsFence: false, sheet: below, dock: shelf, lumiX: shelf.minX + shelf.width * 0.4, lumiEdge: shelfEdge, lumiSize: largeType ? 0.5 : 0.76)
        case .fence(let height, let lumiSize):
            return Layout(fence: height, sheet: below, dock: shelf, lumiX: size.width / 2,
                          lumiEdge: size.height - height + 9 + (hasArrived || reduceMotion ? 0 : height + 160), lumiSize: lumiSize,
                          lumiDepth: (PicketFence.railDepth(height: height) - 9) / lumiSize)
        case .sheet:
            // The whole body, for the hop off the fence; the sheet hides it after that.
            return Layout(sheet: sheetTop, dock: shelf, lumiX: size.width - (largeType ? 62 : 82), lumiEdge: sheetTop, lumiSize: largeType ? 0.36 : 0.46, lumiDepth: 90 * Self.scale)
        }
    }

    private func lumiLayer(_ layer: MascotView.Layer, _ place: Layout, _ size: CGSize, _ edge: CGFloat) -> some View {
        LumiView(mood: mood, scale: Self.scale, layers: [layer], fenceDepth: place.lumiDepth ?? (MascotView.box.maxY - MascotView.cardEdge) * Self.scale)
            .scaleEffect(place.lumiSize, anchor: UnitPoint(x: 0.5, y: edge / size.height))
            .offset(x: place.lumiX - size.width / 2, y: place.lumiEdge - edge)
    }
}
