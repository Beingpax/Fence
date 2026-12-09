import AppKit
import SwiftUI

/// Translucent surfaces: the window is glass, the sidebar is
/// darker glass, and every raised element samples what's behind it rather than painting
/// over it with a flat fill.
///
/// Three rules hold the look together:
/// 1. Nothing uses an opaque background unless Reduce Transparency asks for it.
/// 2. Depth comes from material weight and a hairline, never from heavy shadows.
/// 3. Tint is carried by content and thin strokes, never by large filled rectangles.
enum Surface {
    /// Behind the whole window.
    case window
    /// Sidebar and other full-height chrome.
    case sidebar
    /// A raised card sitting on the window.
    case card
    /// A card that is currently the selected or active one.
    case prominent
    /// Controls: segments, chips, fields.
    case control

    var material: NSVisualEffectView.Material {
        switch self {
        case .window: .underWindowBackground
        case .sidebar: .sidebar
        case .card: .contentBackground
        case .prominent: .selection
        case .control: .headerView
        }
    }
}

/// An `NSVisualEffectView` bridged into SwiftUI, used where the effect must sample the
/// desktop or the window behind it rather than only in-app content.
struct VisualEffect: NSViewRepresentable {
    var surface: Surface = .card
    var blending: NSVisualEffectView.BlendingMode = .behindWindow
    var emphasized: Bool = false

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        // Always vibrant, as in VoiceInk, so the window doesn't go flat grey when it loses focus.
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = surface.material
        view.blendingMode = blending
        view.isEmphasized = emphasized
    }
}

// MARK: - Card surfaces

/// The standard raised surface: a warm paper card, a hairline, and a continuous corner
/// radius. `tint` is accepted for older call sites but no longer colours the card.
struct GlassSurface: ViewModifier {
    var radius: CGFloat = Theme.Radius.card
    var padding: CGFloat? = Theme.Space.base
    var tint: Color?
    var isSelected: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding ?? 0)
            // A plain warm card. No tinted wash: coloured card fills were the most
            // generic-looking thing in the app.
            .background(shape.fill(Palette.card))
            .overlay {
                shape.strokeBorder(
                    isSelected ? Palette.accent : Palette.hairline,
                    lineWidth: isSelected ? 1.5 : 1
                )
            }
    }
}

extension View {
    func glassSurface(
        radius: CGFloat = Theme.Radius.card,
        padding: CGFloat? = Theme.Space.base,
        tint: Color? = nil,
        isSelected: Bool = false
    ) -> some View {
        modifier(GlassSurface(radius: radius, padding: padding, tint: tint, isSelected: isSelected))
    }

    /// Makes the whole window translucent. Applied once, at the root.
    func translucentWindowBackground() -> some View {
        background {
            VisualEffect(surface: .window, blending: .behindWindow)
                .ignoresSafeArea()
        }
    }
}

// MARK: - Section scaffolding

/// A titled group of settings. Replaces `Form`'s grouped sections so the whole app can
/// share one look rather than inheriting three different ones.
struct Panel<Content: View>: View {
    let title: String?
    var subtitle: String?
    var icon: String?
    var help: String?
    var tint: Color?
    @ViewBuilder var content: () -> Content

    init(
        _ title: String? = nil,
        subtitle: String? = nil,
        icon: String? = nil,
        help: String? = nil,
        tint: Color? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.help = help
        self.tint = tint
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.snug) {
            if let title {
                PanelHeading(title: title, icon: icon, help: help, tint: tint)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(padding: Theme.Space.base, tint: tint)
    }
}

struct PanelHeading: View {
    let title: String
    var icon: String?
    var help: String?
    var tint: Color?

    @State private var isShowingHelp = false

    var body: some View {
        HStack(spacing: Theme.Space.tight) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            if let help {
                IconButton(symbol: "info.circle", help: "About \(title)") {
                    isShowingHelp.toggle()
                }
                .accessibilityHint(help)
                .popover(isPresented: $isShowingHelp, arrowEdge: .trailing) {
                    Text(help)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 240, alignment: .leading)
                        .padding(Theme.Space.base)
                }
            }
        }
    }
}

/// A labelled row inside a `Panel`, with the control pushed to the trailing edge.
struct PanelRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Theme.Space.snug)
            control()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Window background

/// VoiceInk's window: the sidebar material sampled from behind the window, with a light
/// wash of the window colour so cards read on it.
struct AppWindowBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                ZStack {
                    VisualEffect(surface: .sidebar, blending: .behindWindow)
                    colorScheme == .dark
                        ? Color(nsColor: NSColor(white: 0.08, alpha: 0.58))
                        : Color(nsColor: .windowBackgroundColor).opacity(0.5)
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Page header

/// Page layout shared by every section, after VoiceInk: one centred column, so titles line
/// up when switching pages.
enum PageLayout {
    static let maxContentWidth: CGFloat = 1100
    static let inset: CGFloat = 24
    static let width: CGFloat = maxContentWidth + inset * 2
    static let sectionSpacing: CGFloat = 22
}

/// The title at the top of a page: VoiceInk's screen header, a bold large title with the
/// page's actions on the trailing side.
///
/// Replaces a `.principal` toolbar item, which macOS 26 renders as a floating capsule
/// stranded in the middle of the title bar.
struct PageHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 12)

            trailing()
        }
        .frame(height: 40)
        .padding(.horizontal, PageLayout.inset)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .frame(maxWidth: PageLayout.width)
        .frame(maxWidth: .infinity)
    }
}

extension PageHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title) { EmptyView() }
    }
}

/// A page: the header pinned at the top, the content scrolling beneath it in the same column.
struct PageScaffold<Trailing: View, Content: View>: View {
    let title: String
    var spacing: CGFloat = PageLayout.sectionSpacing
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    init(
        _ title: String,
        spacing: CGFloat = PageLayout.sectionSpacing,
        @ViewBuilder trailing: @escaping () -> Trailing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.spacing = spacing
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title, trailing: trailing)

            ScrollView {
                VStack(alignment: .leading, spacing: spacing) {
                    content()
                }
                .frame(maxWidth: PageLayout.maxContentWidth, alignment: .topLeading)
                .padding(.horizontal, PageLayout.inset)
                .padding(.top, 6)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

extension PageScaffold where Trailing == EmptyView {
    init(_ title: String, spacing: CGFloat = PageLayout.sectionSpacing, @ViewBuilder content: @escaping () -> Content) {
        self.init(title, spacing: spacing, trailing: { EmptyView() }, content: content)
    }
}

// MARK: - Sidebar

/// Layout constants for the sidebar, matching VoiceInk's.
enum SidebarLayout {
    static let width: CGFloat = 220
    static let horizontalInset: CGFloat = 10
    /// Clears the traffic lights, which sit over the sidebar in a hidden-title-bar window.
    static let topInset: CGFloat = 40
    static let rowSpacing: CGFloat = 3
    static let bottomInset: CGFloat = 14
    static let rowHeight: CGFloat = 38
    static let rowRadius: CGFloat = 10
    static let trailingRadius: CGFloat = 14
}

/// The navigation surface, as in VoiceInk: the system sidebar material with its trailing
/// corners rounded and a hairline down the trailing edge. The strip under the traffic lights
/// drags the window.
struct AppSidebar<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .frame(width: SidebarLayout.width)
            .frame(maxHeight: .infinity)
            .background(SidebarBackground())
            .overlay(alignment: .top) { titleBarStrip }
            .ignoresSafeArea(.container, edges: .top)
    }

    private var titleBarStrip: some View {
        Color.clear
            .frame(height: SidebarLayout.topInset)
            .contentShape(Rectangle())
            .gesture(WindowDragGesture())
            .allowsWindowActivationEvents(true)
            .simultaneousGesture(TapGesture(count: 2).onEnded { Self.performTitleBarDoubleClick() })
            .accessibilityHidden(true)
    }

    /// Follows "Double-click a window's title bar to" in System Settings › Desktop & Dock.
    private static func performTitleBarDoubleClick() {
        guard let window = NSApp.keyWindow else { return }
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": window.performMiniaturize(nil)
        case "None": break
        default: window.performZoom(nil)
        }
    }
}

private struct SidebarBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            bottomTrailingRadius: SidebarLayout.trailingRadius,
            topTrailingRadius: SidebarLayout.trailingRadius,
            style: .continuous
        )
    }

    var body: some View {
        Group {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                VisualEffect(surface: .sidebar, blending: .behindWindow)
                    .overlay(Palette.chrome)
            }
        }
        .clipShape(shape)
        .overlay {
            // Only along the trailing edge and corners; 2 pt clipped so 1 pt sits inside.
            shape
                .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 2)
                .clipShape(shape)
                .mask(alignment: .trailing) {
                    Rectangle().frame(width: SidebarLayout.trailingRadius + 2)
                }
        }
        .ignoresSafeArea(.container, edges: .top)
    }
}

/// A sidebar item, as in VoiceInk: a vivid icon tile and a title; the selected row fills
/// with the accent colour and its title turns white.
struct SidebarRow: View {
    let title: String
    let systemImage: String
    let iconColor: Color
    let isSelected: Bool
    var badgeCount: Int = 0
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: SidebarLayout.rowRadius, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                SidebarIconTile(systemName: systemImage, background: iconColor)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.body.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)

                Spacer(minLength: 0)

                if badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Palette.accent : Palette.onAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(isSelected ? Palette.onAccent : Palette.accent, in: Capsule())
                }
            }
            .foregroundStyle(isSelected ? Palette.onAccent : Palette.ink)
            .padding(.leading, 8)
            .padding(.trailing, 10)
            .frame(height: SidebarLayout.rowHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape
                    .fill(isSelected ? Palette.accent : .clear)
                    .overlay {
                        shape.strokeBorder(isSelected ? Palette.onAccent.opacity(0.18) : .clear, lineWidth: 1)
                    }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: isSelected)
    }
}

/// The small coloured tile behind each sidebar glyph. The top highlight and hairline are
/// what stop it reading as a flat square of colour.
/// A solid system-colour tile with a white symbol, the way macOS draws Settings icons.
/// Drawn at 24 pt in the sidebar; everything scales with `size`, so the pause's feeling
/// icons can use the very same tile larger.
struct SidebarIconTile: View {
    let systemName: String
    let background: Color
    var size: CGFloat = 24

    var body: some View {
        let scale = size / 24
        ZStack {
            RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
                .fill(background)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
                        .fill(Color.white.opacity(0.18))
                        .frame(height: 11 * scale)
                        .blendMode(.screen)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5 * max(1, scale * 0.8))
                }
                .shadow(color: Color.black.opacity(0.18), radius: 1.2 * scale, y: scale)

            Image(systemName: systemName)
                .font(.system(size: 14.5 * scale, weight: .semibold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(Color.white)
                .shadow(color: Color.black.opacity(0.16), radius: 0.5 * scale, y: 0.5 * scale)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Sliding panel

/// A panel that slides in over the content from the trailing edge: VoiceInk's side panel.
///
/// Flush to the window's top, bottom and trailing edges and rounded only on its leading
/// corners. Drawn in the same sidebar material as the sidebar, with a hairline down the
/// leading edge and a soft shadow. The page behind stops taking input while it's open.
struct SlidingPanel<PanelContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    var width: CGFloat = 400
    let onOutsideClick: () -> Void
    @ViewBuilder var panel: () -> PanelContent

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private let cornerRadius: CGFloat = 14
    // Extra offset so the shadow finishes off-screen.
    private let offscreenOvershoot: CGFloat = 48

    // No bounce: an overshoot would gap the window edge.
    private var animation: Animation {
        if reduceMotion { return .easeOut(duration: 0.15) }
        return .smooth(duration: isPresented ? 0.34 : 0.3)
    }

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(!isPresented)
            .accessibilityHidden(isPresented)
            .overlay(alignment: .trailing) { panelOverlay }
    }

    private var panelOverlay: some View {
        GeometryReader { geometry in
            ZStack(alignment: .trailing) {
                if isPresented {
                    let panelWidth = min(max(width, 360), 460, geometry.size.width)

                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onOutsideClick)
                        .padding(.trailing, panelWidth)
                        .accessibilityHidden(true)

                    panelSurface
                        .frame(width: panelWidth)
                        .transition(reduceMotion ? .opacity : .offset(x: panelWidth + offscreenOvershoot))
                        .zIndex(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            // Scoped here so page changes don't animate along with the panel.
            .animation(animation, value: isPresented)
        }
        .clipped()
        // Full height, up past the hidden title bar.
        .ignoresSafeArea()
    }

    private var panelSurface: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: cornerRadius,
            bottomLeadingRadius: cornerRadius,
            style: .continuous
        )
        return panel()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { SlidingPanelSurface(shape: shape, cornerRadius: cornerRadius) }
            .clipShape(shape)
            .contentShape(shape)
            // Outside the clip so the shadow shows.
            .background {
                shape
                    .fill(Color(nsColor: .windowBackgroundColor))
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.06), radius: 12, x: -2)
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
    }
}

/// The side panel's surface: the sidebar material, a dark-mode shade, and a hairline only
/// down the leading edge.
private struct SlidingPanelSurface: View {
    let shape: UnevenRoundedRectangle
    let cornerRadius: CGFloat

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                VisualEffect(surface: .sidebar, blending: .behindWindow)
                    .overlay(Palette.chrome)
            }
        }
        .overlay {
            shape
                .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 2)
                .clipShape(shape)
                .mask(alignment: .leading) {
                    Rectangle().frame(width: cornerRadius + 2)
                }
        }
    }
}

/// VoiceInk's sheet surface: the window material under a frosted card fill. Put it behind a
/// sheet's whole content.
struct AppSheetBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                ZStack {
                    AppWindowBackground()
                    Palette.card
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// VoiceInk's onboarding backdrop: the sidebar material with a dark-mode shade.
struct OnboardingBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                VisualEffect(surface: .sidebar, blending: .behindWindow)
                    .overlay(Palette.chrome)
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Presents a trailing panel that slides over this view.
    func slidingPanel<PanelContent: View>(
        isPresented: Binding<Bool>,
        width: CGFloat = 400,
        onOutsideClick: @escaping () -> Void,
        @ViewBuilder panel: @escaping () -> PanelContent
    ) -> some View {
        modifier(SlidingPanel(isPresented: isPresented, width: width, onOutsideClick: onOutsideClick, panel: panel))
    }
}
