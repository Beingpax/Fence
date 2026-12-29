import SwiftUI

/// The shackle comes down as `pull` goes to 1, and snaps in when it's shut.
struct Padlock: View {
    /// What's written on it; a keyhole when there's nothing to say.
    struct Face: Equatable { var label: String; var words: String }

    let face: Face?
    let pull: Binding<CGFloat>
    let isShut: Bool
    /// 1 on the iPhone, smaller on the Mac.
    var scale: CGFloat = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var knock: CGFloat = 0

    private static let size = CGSize(width: 252, height: 148)
    private static let open: CGFloat = 40
    /// What's left to snap shut once the slider reaches the end.
    private static let last: CGFloat = 10

    private var lift: CGFloat { isShut ? 0 : Self.open - (Self.open - Self.last) * pull.wrappedValue }

    var body: some View {
        ZStack(alignment: .bottom) {
            Shackle()
                .stroke(LinearGradient(colors: [Color(white: 0.9), Color(white: 0.66), Color(white: 0.82)], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 24 * scale, lineCap: .round))
                .frame(width: 124 * scale, height: 146 * scale)
                .offset(y: (-80 - lift) * scale)
                .animation(.easeIn(duration: 0.1), value: isShut)
            RoundedRectangle(cornerRadius: 40 * scale, style: .continuous).fill(Palette.accentSolid.gradient)
                .overlay { RoundedRectangle(cornerRadius: 40 * scale, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .clear], startPoint: .top, endPoint: .center), lineWidth: 1.5) }
                .overlay { writing.foregroundStyle(.white).padding(.horizontal, 20 * scale) }
                .frame(width: Self.size.width * scale, height: Self.size.height * scale)
                .shadow(color: Palette.accentSolid.opacity(0.28), radius: 16 * scale, y: 8 * scale)
        }
        .frame(height: 288 * scale, alignment: .bottom)
        .offset(y: knock * scale)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onChange(of: isShut) { if isShut, !reduceMotion { jolt() } }
    }

    @ViewBuilder private var writing: some View {
        if let face {
            VStack(spacing: -4 * scale) {
                Text(face.label).font(.system(.headline, design: .rounded, weight: .semibold)).opacity(0.85)
                Text(face.words).font(.system(size: 66 * scale, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.35).contentTransition(.numericText())
            }
        } else {
            Keyhole().fill(.white).frame(width: 38 * scale, height: 64 * scale)
        }
    }

    private func jolt() {
        Task {
            try? await Task.sleep(for: .seconds(0.08))
            withAnimation(.easeOut(duration: 0.07)) { knock = 9 }
            try? await Task.sleep(for: .seconds(0.07))
            withAnimation(.spring(duration: 0.4, bounce: 0.5)) { knock = 0 }
        }
    }
}

private struct Shackle: Shape {
    /// The free leg is shorter, so it comes out while the other stays in.
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.width / 2))
        path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + rect.width / 2), radius: rect.width / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - rect.height * 0.37))
        return path
    }
}

private struct Keyhole: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path(ellipseIn: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.width))
        path.addLines([CGPoint(x: rect.midX - rect.width * 0.2, y: rect.minY + rect.width * 0.6), CGPoint(x: rect.midX + rect.width * 0.2, y: rect.minY + rect.width * 0.6),
                       CGPoint(x: rect.midX + rect.width * 0.36, y: rect.maxY), CGPoint(x: rect.midX - rect.width * 0.36, y: rect.maxY)])
        path.closeSubpath()
        return path
    }
}
