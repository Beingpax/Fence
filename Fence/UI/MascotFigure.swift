import ImageIO
import SwiftUI

/// The mascot people picked, made of pictures and moved by the same gentle idle as the drawn
/// one: it breathes, sways, blinks and flicks its antenna.
///
/// Same box, layers and clock as `MascotView`, which stands in if a picture is missing.
struct MascotFigure: View {
    let mood: MascotMood
    let layer: MascotView.Layer
    /// False under Reduce Motion.
    let animates: Bool
    let start: Date
    let pointScale: CGFloat
    /// Nil follows the choice in Settings.
    let character: MascotCharacter?
    /// Set where the screen draws a big fence in front: how far below the card's edge the body
    /// shows between the pickets, in points. The flower then leaves its own small fence out.
    let fenceDepth: CGFloat?

    @AppStorage(MascotCharacter.storageKey, store: MascotCharacter.store) private var chosen = MascotCharacter.lumi
    @Environment(\.windowIsVisible) private var windowIsVisible

    init(
        mood: MascotMood,
        layer: MascotView.Layer,
        animates: Bool,
        start: Date,
        pointScale: CGFloat = MascotView.scale,
        character: MascotCharacter? = nil,
        fenceDepth: CGFloat? = nil
    ) {
        self.mood = mood
        self.layer = layer
        self.animates = animates
        self.start = start
        self.pointScale = pointScale
        self.character = character
        self.fenceDepth = fenceDepth
    }

    var body: some View {
        let size = MascotView.size(pointScale: pointScale)
        if let art = MascotLibrary.art(for: character ?? chosen, mood: mood) {
            OwnRenderLoop(running: animates && windowIsVisible) { [mood, layer, animates, start, pointScale, fenceDepth] date in
                MascotStill(
                    rig: MascotPictureRig(
                        art: art,
                        pose: mood.pose,
                        t: animates ? date.timeIntervalSince(start) : 0.7,
                        moving: animates,
                        behindFence: fenceDepth != nil
                    ),
                    layer: layer,
                    pointScale: pointScale,
                    depth: fenceDepth
                )
            }
            .frame(width: size.width, height: size.height)
            .accessibilityHidden(true)
        } else {
            MascotView(mood: mood, layer: layer, animates: animates, start: start, pointScale: pointScale)
        }
    }
}

/// One frame of the idle.
private struct MascotStill: View {
    let rig: MascotPictureRig
    let layer: MascotView.Layer
    let pointScale: CGFloat
    /// How far below the card's edge to draw. Nil stops where the box does.
    let depth: CGFloat?

    var body: some View {
        let size = MascotView.size(pointScale: pointScale)
        Canvas(rendersAsynchronously: false) { context, _ in
            context.scaleBy(x: pointScale, y: pointScale)
            context.translateBy(x: -MascotView.box.minX, y: -MascotView.box.minY)
            switch layer {
            case .body: rig.drawBody(in: context)
            case .hands: rig.drawHands(in: context)
            }
        }
        .frame(width: size.width, height: depth.map { MascotView.cardEdgeOffset(pointScale: pointScale) + $0 } ?? size.height)
        .frame(width: size.width, height: size.height, alignment: .top)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Pictures

/// One mood's pictures. Every rect and point is in `MascotView`'s design units.
private struct MascotArt {
    /// The parts that move on their own. `half` and `shut` are the eyes mid-blink.
    enum Part: String, CaseIterable {
        case body, half, shut, antenna, leftArm, rightArm, ground, hands
    }

    /// What a part turns about, and where the light is.
    enum Joint: String, CaseIterable {
        case antenna, leftArm, rightArm, light
    }

    /// The small things that float around the head.
    enum Mark: String {
        case star, question, z, steam

        init?(_ mood: MascotMood) {
            switch mood {
            case .happy, .cheer, .proud: self = .star
            case .curious, .thinking: self = .question
            case .resting: self = .z
            case .annoyed: self = .steam
            case .idle, .hello, .shy, .cheeky, .worried, .sad: return nil
            }
        }
    }

    struct Picture {
        let image: Image
        let rect: CGRect
    }

    let character: MascotCharacter
    let mood: MascotMood
    let parts: [Part: Picture]
    let joints: [Joint: CGPoint]
    let markImage: Image?
}

/// Loads pictures the first time a mood shows and keeps them.
@MainActor
private enum MascotLibrary {
    /// `Mascots.json`: where each picture sits, keyed by character and mood.
    private struct Sheet: Decodable {
        let parts: [String: [Double]]
        let joints: [String: [Double]]
    }

    private static let sheets: [String: Sheet] = {
        guard let url = MascotLibrary.file("Mascots", "json"),
              let data = try? Data(contentsOf: url)
        else { return [:] }
        return (try? JSONDecoder().decode([String: Sheet].self, from: data)) ?? [:]
    }()

    private static var loadedArt: [String: MascotArt] = [:]
    private static var loadedImages: [String: Image] = [:]

    static func art(for character: MascotCharacter, mood: MascotMood) -> MascotArt? {
        let name = "\(character.filePrefix)-\(mood.rawValue)"
        if let known = loadedArt[name] { return known }
        guard let sheet = sheets[name] else { return nil }

        var parts: [MascotArt.Part: MascotArt.Picture] = [:]
        for part in MascotArt.Part.allCases {
            guard let place = sheet.parts[part.rawValue], place.count == 4 else { continue }
            // Every mood stands on the same ground.
            let file = part == .ground ? "\(character.filePrefix)-ground" : "\(name)-\(part.rawValue)"
            guard let picture = image(file) else { return nil }
            parts[part] = MascotArt.Picture(
                image: picture,
                rect: CGRect(x: place[0], y: place[1], width: place[2], height: place[3])
            )
        }
        guard parts[.body] != nil else { return nil }

        var joints: [MascotArt.Joint: CGPoint] = [:]
        for joint in MascotArt.Joint.allCases {
            guard let point = sheet.joints[joint.rawValue], point.count == 2 else { continue }
            joints[joint] = CGPoint(x: point[0], y: point[1])
        }

        let made = MascotArt(
            character: character,
            mood: mood,
            parts: parts,
            joints: joints,
            markImage: MascotArt.Mark(mood).flatMap { image("Mascot-\($0.rawValue)") }
        )
        loadedArt[name] = made
        return made
    }

    private static func image(_ name: String) -> Image? {
        if let known = loadedImages[name] { return known }
        guard let url = file(name, "jxl"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let picture = CGImageSourceCreateImageAtIndex(source, 0, nil).flatMap(bitmap)
        else { return nil }
        let made = Image(decorative: picture, scale: 1).interpolation(.high)
        loadedImages[name] = made
        return made
    }

    /// The iOS app keeps the pictures in a folder of their own; the Mac app doesn't.
    nonisolated private static func file(_ name: String, _ type: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: type)
            ?? Bundle.main.url(forResource: name, withExtension: type, subdirectory: "Mascots")
    }

    /// A plain bitmap, so the file is never decoded again mid-animation.
    nonisolated private static func bitmap(_ picture: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        return context.makeImage()
    }
}

// MARK: - Drawing

/// One frame, `t` seconds in. The pictures already carry the pose; this adds only the idle.
private struct MascotPictureRig {
    let art: MascotArt
    let pose: MascotPose
    let t: Double
    /// False under Reduce Motion: no hops, blinks, waves or taps.
    let moving: Bool
    let behindFence: Bool

    // MARK: Body layer

    func drawBody(in context: GraphicsContext) {
        let hop = moving ? abs(sin(t * 4.4)) * 3 * pose.bounce : 0
        let bob = sin(t * pose.bobSpeed) * pose.bobAmplitude * 0.5 - hop
        let breath = sin(t * 2) * 0.012

        // Marks float with the body but don't sway with it.
        var base = context
        base.translateBy(x: 0, y: bob)

        // Swaying and breathing pivot below the card's edge, so the head travels most.
        var figure = swung(base, about: CGPoint(x: 0, y: 44), by: sway)
        figure.translateBy(x: 0, y: 44)
        figure.scaleBy(x: 1 + breath, y: 1 - breath)
        figure.translateBy(x: 0, y: -44)

        let antenna = swung(figure, about: art.joints[.antenna] ?? .zero, by: antennaSway)
        drawLight(in: art.parts[.antenna] == nil ? figure : antenna)
        if isBehind { drawMark(in: base) }

        draw(.body, in: figure)
        if let eyes = blinkingEyes { draw(eyes, in: figure) }
        draw(.antenna, in: antenna)
        // Both arms swing inward from where the picture holds them.
        draw(.leftArm, in: swung(figure, about: art.joints[.leftArm] ?? .zero, by: -wave))
        draw(.rightArm, in: swung(figure, about: art.joints[.rightArm] ?? .zero, by: wave))
        if !behindFence { draw(.ground, in: context) }

        if !isBehind { drawMark(in: base) }
    }

    /// A flower gives more in the breeze than a creature does.
    private var sway: Double {
        switch art.character {
        case .lumi: sin(t * 0.55) * 0.02
        case .sunflower: sin(t * 0.9) * 0.026 + sin(t * 0.53) * 0.014
        }
    }

    private var antennaSway: Double {
        let droop = max(0, min(1, pose.antennaDroop))
        return sin(t * 1.8) * 0.12 * (1 - droop * 0.6) + (moving ? MascotIdle.twitch(at: t) * 0.25 : 0)
    }

    private var wave: Double {
        moving ? sin(t * 7) * 0.09 - 0.08 : 0
    }

    /// Nil while the eyes are open, and in moods that keep them shut.
    private var blinkingEyes: MascotArt.Part? {
        guard moving else { return nil }
        let blink = MascotIdle.blink(at: t)
        return blink > 0.75 ? .shut : blink > 0.2 ? .half : nil
    }

    /// The mood's light: a halo round Lumi's bulb, a soft one behind the flower.
    private func drawLight(in context: GraphicsContext) {
        guard let point = art.joints[.light] else { return }
        let pulse: Double = switch pose.pulse {
        case .gentle: 0.9 + 0.1 * sin(t * 2.4)
        case .cross: 0.75 + 0.25 * sin(t * 7)
        }
        let (radius, opacity): (Double, Double) = switch art.character {
        case .lumi: (26, 0.55)
        case .sunflower: (58, 0.4)
        }
        let strength = max(0, min(1.4, pose.glowStrength * pulse)) * opacity
        context.fill(
            Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(
                Gradient(colors: [pose.glow.opacity(strength), pose.glow.opacity(0)]),
                center: point, startRadius: 2, endRadius: radius
            )
        )
    }

    // MARK: Hands layer

    /// The paws over the card's edge, with a soft shadow on it. They drift and tap one at a time.
    func drawHands(in context: GraphicsContext) {
        guard art.parts[.hands] != nil else { return }
        let box = MascotView.box
        for side in [-1.0, 1.0] {
            let tap = moving ? pose.tap * max(0, sin(t * 12 + (side > 0 ? 0 : 1.8))) * 3 : 0
            var hand = context
            hand.clip(to: Path(CGRect(x: side < 0 ? box.minX : 0, y: box.minY, width: box.width / 2, height: box.height)))
            hand.addFilter(.shadow(color: .black.opacity(0.22), radius: 1.6, y: 1.2))
            hand.translateBy(x: 0, y: sin(t * 2 + side) * 0.8 - tap)
            draw(.hands, in: hand)
        }
    }

    // MARK: Marks

    /// Stars and steam come from behind the head; a question mark and z's float beside it.
    private var isBehind: Bool {
        switch MascotArt.Mark(art.mood) {
        case .star, .steam: true
        case .question, .z, nil: false
        }
    }

    /// Beside the top of the head, on the right.
    private var corner: CGPoint {
        switch art.character {
        case .lumi: CGPoint(x: 53, y: -57)
        case .sunflower: CGPoint(x: 56, y: -66)
        }
    }

    private func drawMark(in context: GraphicsContext) {
        guard let image = art.markImage, let mark = MascotArt.Mark(art.mood) else { return }
        switch mark {
        case .star:
            let middle: Double = art.character == .lumi ? -36 : -38
            for index in 0..<5 {
                let i = Double(index), angle = i / 5 * 2 * .pi + t * 0.5
                stamp(image, x: cos(angle) * 68, y: middle + sin(angle) * 46,
                      scale: 0.5 + 0.14 * sin(t * 3 + i * 1.7), in: context)
            }
        case .question:
            // Thinking leans left and curiosity right, so the mark takes the free side.
            let side: Double = art.mood == .curious ? -1 : 1
            stamp(image, x: corner.x * side, y: corner.y + sin(t * 2.2) * 2, scale: 0.9, in: context)
        case .z:
            for index in 0..<3 {
                let phase = (t * 0.35 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                stamp(image, x: corner.x - 14 + phase * 26, y: corner.y + 16 - phase * 42,
                      scale: 0.25 + phase * 0.3, opacity: sin(phase * .pi), in: context)
            }
        case .steam:
            for side in [-1.0, 1.0] {
                var half = context
                half.scaleBy(x: side, y: 1)
                for index in 0..<2 {
                    let phase = (t * 0.8 + Double(index) * 0.5 + (side > 0 ? 0.25 : 0)).truncatingRemainder(dividingBy: 1)
                    stamp(image, x: corner.x - 13 + phase * 10, y: corner.y + 15 - phase * 21,
                          scale: 0.35 + phase * 0.4, opacity: (1 - phase) * 0.95, in: half)
                }
            }
        }
    }

    /// A mark's picture is 36 units square, the mark in its middle.
    private func stamp(_ image: Image, x: Double, y: Double, scale: Double, opacity: Double = 1, in context: GraphicsContext) {
        guard scale > 0.02, opacity > 0.01 else { return }
        var mark = context
        mark.opacity = opacity
        let side = 36 * scale
        mark.draw(image, in: CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side))
    }

    // MARK: Helpers

    private func draw(_ part: MascotArt.Part, in context: GraphicsContext) {
        guard let picture = art.parts[part] else { return }
        context.draw(picture.image, in: picture.rect)
    }

    private func swung(_ context: GraphicsContext, about point: CGPoint, by angle: Double) -> GraphicsContext {
        var turned = context
        turned.translateBy(x: point.x, y: point.y)
        turned.rotate(by: .radians(angle))
        turned.translateBy(x: -point.x, y: -point.y)
        return turned
    }
}
