import SwiftUI

struct PretendDock: View {
    @Binding var frame: CGRect
    let reach: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nudging = false

    private static let apps: [(name: String, symbol: String, color: Color)] = [
        ("Feed", "play.square.stack.fill", .pink), ("Videos", "play.rectangle.fill", .red), ("Chat", "message.fill", .green), ("News", "newspaper.fill", .orange),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.apps, id: \.name) { app in
                let isFeed = app.name == "Feed"
                Button { Haptics.shared.tap(); reach(app.name) } label: {
                    IconTile(symbol: app.symbol, color: app.color, size: 64)
                        .scaleEffect(isFeed && nudging ? 1.08 : 1)
                        .shadow(color: isFeed ? .pink.opacity(nudging ? 0.9 : 0.4) : .black.opacity(0.15), radius: isFeed ? 16 : 5)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(app.name)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 16)
        .frame(maxWidth: 420)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .onAppear {
            if !reduceMotion { withAnimation(.easeInOut(duration: 1.1).repeatForever().delay(0.9)) { nudging = true } }
        }
    }
}

struct PretendReach: View {
    var app = "Feed"
    let onFinish: () -> Void
    @State private var pause: PauseRequest?
    @State private var closed = false

    var body: some View {
        ZStack {
            if let pause {
                PauseView(request: pause, startsAtReward: closed, onFinish: onFinish).transition(.opacity)
            } else {
                shield.transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: pause)
    }

    private var shield: some View {
        let copy = ShieldCopy.make(name: app, visits: 0)
        return VStack(spacing: 14) {
            Spacer()
            LumiAtFence(mood: .curious, scale: 0.9, height: 46, picketWidth: 20).frame(width: 131).clipShape(.rect)
            Text(copy.title).font(.title2.weight(.semibold))
            Text(copy.subtitle).foregroundStyle(.white.opacity(0.72))
            Spacer()
            Button { closed = true; pause = PauseRequest(isPractice: true) } label: {
                Text("Close").font(.body.weight(.semibold)).foregroundStyle(Palette.ink).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large).tint(.white)
            Button { pause = PauseRequest(isPractice: true) } label: {
                Text("I want to open it").font(.body.weight(.medium)).foregroundStyle(.white.opacity(0.85)).frame(maxWidth: .infinity).padding(.vertical, 10)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(.horizontal, 32).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.07, green: 0.1, blue: 0.17).ignoresSafeArea())
    }
}
