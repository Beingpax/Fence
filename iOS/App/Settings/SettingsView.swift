import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @AppStorage(Preference.soundsKey, store: Shared.defaults) private var sounds = true
    @AppStorage(Preference.hapticsKey, store: Shared.defaults) private var haptics = true
    @AppStorage(Preference.notificationsKey, store: Shared.defaults) private var wantsNotifications = true
    @AppStorage(MascotCharacter.storageKey, store: MascotCharacter.store) private var mascot = MascotCharacter.lumi
    @State private var notifications = UNAuthorizationStatus.notDetermined

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if !model.isAuthorized { PermissionCard() }
                    RowsCard(inset: 62) {
                        Toggle(isOn: $sounds) { row("Sounds", "speaker.wave.2.fill", .pink) }.cardRow()
                        Toggle(isOn: $haptics) { row("Haptics", "iphone.radiowaves.left.and.right", .indigo) }.cardRow()
                        Toggle(isOn: Binding(get: { notifications == .authorized && wantsNotifications }, set: { setNotifications($0) })) { row("Notifications", "bell.fill", .red) }
                            .accessibilityHint("When your few minutes are up, and a kind word when you close something").cardRow()
                    }
                    mascots
                    practice
                }
                .padding(.horizontal, Metrics.side).padding(.vertical, 12)
                .column()
            }
            .background(Palette.page)
            .tint(Palette.positive)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } }
            .task(id: scenePhase) { await readNotifications() }
        }
    }

    private var mascots: some View {
        let layout = largeType ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 14) {
            CardTitle("Mascot")
            layout {
                ForEach(MascotCharacter.allCases) { character in
                    MascotTile(character: character, isOn: character == mascot) { mascot = character }
                }
            }
        }
        .card()
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Want to practise?").font(.rounded(.title2, .bold)).accessibilityAddTraits(.isHeader)
            BigButton(title: "Try the pause") { model.present(PauseRequest(isPractice: true)) }.padding(.top, 14)
        }
        .fixedSize(horizontal: false, vertical: true)
        .card(padding: 22)
        .lumiLooksOver(.cheeky, x: 24)
        .padding(.top, largeType ? 12 : MascotView.cardEdgeOffset(pointScale: 1) + 4)
    }

    private func row(_ title: String, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 14) { IconTile(symbol: symbol, color: color); Text(title).foregroundStyle(Color.primary) }
    }

    private func readNotifications() async { notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }

    private func setNotifications(_ on: Bool) {
        wantsNotifications = on
        guard on, notifications != .authorized else { return }
        Task {
            if notifications == .denied, let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url); return }
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            await readNotifications()
        }
    }
}

/// Behind the tile's label, as it is behind every sheet.
private struct MascotTile: View {
    let character: MascotCharacter
    let isOn: Bool
    let action: () -> Void

    private static let scale: CGFloat = 0.85
    private static let headroom: CGFloat = 6

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous), edge = MascotView.cardEdgeOffset(pointScale: Self.scale)
        Button { Haptics.shared.tap(); action() } label: {
            VStack(spacing: 0) {
                Color.clear.frame(height: edge + Self.headroom)
                    .overlay(alignment: .top) { figure(.body) }
                    .clipped()
                HStack(spacing: 6) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle").foregroundStyle(isOn ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.tertiary))
                        .contentTransition(.symbolEffect(.replace))
                    Text(character.name).foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.6)
                }
                .font(.rounded(.headline, .semibold))
                .padding(.horizontal, 8).padding(.top, 18).padding(.bottom, 12)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Palette.card)
            }
            .overlay(alignment: .top) { figure(.hands) }
            .background(Palette.well)
            .clipShape(shape)
            .overlay { shape.strokeBorder(isOn ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(Color.primary.opacity(0.12)), lineWidth: isOn ? 3 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(character.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func figure(_ layer: MascotView.Layer) -> some View {
        LumiView(mood: .idle, scale: Self.scale, layers: [layer], character: character).offset(y: Self.headroom)
    }
}
