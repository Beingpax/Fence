import SwiftUI

struct Picket: Shape {
    func path(in rect: CGRect) -> Path {
        let shoulder = rect.minY + rect.width * 0.92, radius = rect.width * 0.13
        let corners = [CGPoint(x: rect.midX, y: rect.minY - radius * 0.35), CGPoint(x: rect.maxX, y: shoulder),
                       CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX, y: shoulder)]
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        for index in [4, 0, 1, 2, 3] {
            path.addArc(tangent1End: corners[index], tangent2End: corners[(index + 1) % 5], radius: radius)
        }
        path.closeSubpath()
        return path
    }
}

struct PicketFence: View {
    var isUp: Bool
    var light: Color = .white
    var picketWidth: CGFloat = 34
    var height: CGFloat = 112
    var restingHeight: CGFloat = 26

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let buried: CGFloat = 40
    private static let rails: [CGFloat] = [0.36, 0.72]

    /// From the tips of the pickets down to the upper rail.
    static func railDepth(height: CGFloat, picketWidth: CGFloat = 34) -> CGFloat { height * rails[0] - picketWidth * 0.22 }

    private var pitch: CGFloat { picketWidth * 1.387 }

    var body: some View {
        GeometryReader { space in
            let half = Int((space.size.width / 2 / pitch).rounded(.up))
            let sunk = isUp ? 0 : height - restingHeight
            ZStack(alignment: .bottom) {
                ForEach(Self.rails, id: \.self) { at in
                    Rectangle()
                        .fill(light.opacity(0.62))
                        .frame(height: picketWidth * 0.44)
                        .offset(y: -height * (1 - at) + picketWidth * 0.22 + sunk)
                        .animation(rise(after: 0), value: isUp)
                }
                ForEach(-half...half, id: \.self) { index in
                    Picket()
                        .fill(LinearGradient(colors: [light, light.mix(with: .black, by: 0.1)], startPoint: .top, endPoint: .bottom))
                        .frame(width: picketWidth, height: height - (index.isMultiple(of: 2) ? 0 : 9) + Self.buried)
                        .shadow(color: .black.opacity(0.16), radius: 3, y: 1)
                        .offset(x: CGFloat(index) * pitch, y: Self.buried + sunk)
                        .animation(rise(after: Double(abs(index)) * 0.05), value: isUp)
                }
            }
            .frame(width: space.size.width, height: space.size.height, alignment: .bottom)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func rise(after delay: Double) -> Animation {
        reduceMotion ? .easeOut(duration: 0.25) : .spring(duration: 0.65, bounce: 0.38).delay(delay)
    }
}
