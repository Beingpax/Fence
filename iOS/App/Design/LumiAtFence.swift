import SwiftUI

/// Lumi, or the Sunflower if that's who was picked in Settings.
struct LumiView: View {
    let mood: MascotMood
    var scale: CGFloat = 1.1
    var layers: [MascotView.Layer] = [.body, .hands]
    var character: MascotCharacter?
    var fenceDepth: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        ZStack {
            ForEach(Array(layers.enumerated()), id: \.offset) { _, layer in
                MascotFigure(mood: mood, layer: layer, animates: !reduceMotion, start: start, pointScale: scale, character: character, fenceDepth: fenceDepth)
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    func lumiLooksOver(_ mood: MascotMood, scale: CGFloat = 1, x: CGFloat = 20) -> some View { modifier(LumiLooksOver(mood: mood, scale: scale, x: x)) }
}

private struct LumiLooksOver: ViewModifier {
    let mood: MascotMood
    let scale: CGFloat
    let x: CGFloat
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType

    func body(content: Content) -> some View {
        content.background(alignment: .topTrailing) { layer(.body) }.overlay(alignment: .topTrailing) { layer(.hands) }
    }

    @ViewBuilder private func layer(_ layer: MascotView.Layer) -> some View {
        if !largeType {
            LumiView(mood: mood, scale: scale, layers: [layer]).offset(x: -x, y: 7 - MascotView.cardEdgeOffset(pointScale: scale)).allowsHitTesting(false)
        }
    }
}

struct LumiAtFence: View {
    let mood: MascotMood
    var isUp = true
    var light: Color = .white
    var scale: CGFloat = 1.15
    var height: CGFloat = 112
    var picketWidth: CGFloat = 34

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let edge = MascotView.cardEdgeOffset(pointScale: scale)
        let top = (isUp ? height : 26) - 9
        let above = MascotView.size(pointScale: scale).height - edge
        let depth = PicketFence.railDepth(height: height, picketWidth: picketWidth) - 9
        ZStack(alignment: .bottom) {
            LumiView(mood: mood, scale: scale, layers: [.body], fenceDepth: depth)
                .offset(y: above - top)
                .animation(move, value: isUp)
            PicketFence(isUp: isUp, light: light, picketWidth: picketWidth, height: height)
            LumiView(mood: mood, scale: scale, layers: [.hands], fenceDepth: depth)
                .offset(y: above - top)
                .animation(move, value: isUp)
        }
        .frame(maxWidth: .infinity, alignment: .bottom)
        .frame(height: height + edge, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private var move: Animation { reduceMotion ? .easeOut(duration: 0.25) : .spring(duration: 0.7, bounce: 0.35) }
}
