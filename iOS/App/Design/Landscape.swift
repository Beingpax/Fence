import ImageIO
import SwiftUI

struct Landscape: Equatable, Sendable {
    enum Place: String, CaseIterable, Sendable {
        case acaciaPlain = "acacia-plain", redDune = "red-dune", snowyRidge = "snowy-ridge", greenHills = "green-hills"
    }

    enum Light: String, CaseIterable, Sendable {
        case sunrise, morning, afternoon, sunset, night

        init(at date: Date, calendar: Calendar = .current) {
            switch calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date) {
            case 300..<540: self = .sunrise
            case 540..<780: self = .morning
            case 780..<1020: self = .afternoon
            case 1020..<1230: self = .sunset
            default: self = .night
            }
        }

        var onWhite: Color {
            switch self {
            case .sunrise: Color(red: 1, green: 0.95, blue: 0.9)
            case .morning, .afternoon: .white
            case .sunset: Color(red: 1, green: 0.91, blue: 0.85)
            case .night: Color(red: 0.66, green: 0.72, blue: 0.88)
            }
        }
    }

    var place: Place
    var light: Light

    init(at date: Date = .now, calendar: Calendar = .current) {
        light = Light(at: date, calendar: calendar)
        let reference = calendar.date(from: DateComponents(year: 2001, month: 1, day: 1)) ?? date
        let days = calendar.dateComponents([.day], from: reference, to: calendar.startOfDay(for: date)).day ?? 0
        place = Place.allCases[(days % 4 + 4) % 4]
        #if DEBUG
        place = UserDefaults.standard.string(forKey: "debugPlace").flatMap(Place.init) ?? place
        light = UserDefaults.standard.string(forKey: "debugLight").flatMap(Light.init) ?? light
        #endif
    }

    var resource: String { "PauseWallpaper-\(place.rawValue)-\(light.rawValue)" }

    var scrim: Double {
        switch (place, light) {
        case (_, .sunrise): 0.5
        case (_, .morning), (_, .afternoon): 0.52
        case (_, .sunset), (.snowyRidge, .night): 0.4
        case (_, .night): 0.18
        }
    }
}

private actor PhotoLibrary {
    static let shared = PhotoLibrary()
    private var cache: [String: CGImage] = [:]

    func image(_ name: String) -> CGImage? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "jxl", subdirectory: "Wallpapers"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil).flatMap(Self.bitmap) else { return nil }
        if cache.count >= 2 { cache.removeAll() }
        cache[name] = image
        return image
    }
}

private extension PhotoLibrary {
    /// A plain bitmap: otherwise the file is decoded again on the main thread mid-animation.
    static func bitmap(_ image: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }
}

struct LandscapePhoto: View {
    let landscape: Landscape
    var drifts = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: CGImage?
    @State private var drifting = false

    var body: some View {
        Color(red: 0.06, green: 0.09, blue: 0.14)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(drifting ? 1.1 : 1.02)
                        .offset(x: drifting ? -10 : 6)
                        .transition(.opacity)
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: landscape) {
                let next = await PhotoLibrary.shared.image(landscape.resource)
                withAnimation(.easeOut(duration: 0.5)) { image = next }
                guard drifts, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 40).repeatForever(autoreverses: true)) { drifting = true }
            }
    }
}
