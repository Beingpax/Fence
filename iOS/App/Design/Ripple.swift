import SwiftUI

extension View {
    func ripples(from origin: UnitPoint, trigger: Int) -> some View { modifier(Ripple(origin: origin, trigger: trigger)) }

    func arrives(_ order: Int) -> some View { modifier(Arrival(order: order)) }
}

private struct Ripple: ViewModifier {
    let origin: UnitPoint
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated private static let seconds = 1.9
    nonisolated private static let amplitude = 16.0

    func body(content: Content) -> some View {
        let trigger = reduceMotion ? 0 : trigger
        content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, time in
            view.visualEffect { effect, space in
                effect.layerEffect(
                    ShaderLibrary.fenceRipple(.float2(space.size.width * origin.x, space.size.height * origin.y), .float(time), .float(Self.amplitude)),
                    maxSampleOffset: CGSize(width: Self.amplitude, height: Self.amplitude),
                    isEnabled: time > 0 && time < Self.seconds
                )
            }
        } keyframes: { _ in
            MoveKeyframe(0)
            LinearKeyframe(Self.seconds, duration: Self.seconds)
        }
        // Built ahead, or the first ripple stalls everything moving with it.
        .task { try? await ShaderLibrary.fenceRipple(.float2(0, 0), .float(0), .float(0)).compile(as: .layerEffect) }
    }
}

private struct Arrival: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHere = false

    func body(content: Content) -> some View {
        content
            .opacity(isHere ? 1 : 0)
            .offset(y: isHere || reduceMotion ? 0 : 22)
            .scaleEffect(isHere || reduceMotion ? 1 : 0.97)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.55, bounce: 0.24).delay(0.04 + Double(order) * 0.045)) { isHere = true }
            }
    }
}
