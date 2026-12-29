// A shield shows only still images, so they're rendered once. Run render-shield-art.sh.
import AppKit
import SwiftUI

private struct ShieldArt: View {
    let character: MascotCharacter
    let mood: MascotMood

    var body: some View {
        let scale: CGFloat = 1.0, edge = MascotView.cardEdgeOffset(pointScale: scale)
        let size = MascotView.size(pointScale: scale), height: CGFloat = 46, pitch: CGFloat = 27.7
        ZStack(alignment: .bottom) {
            figure(.body, scale).offset(y: size.height - edge - height + 8)
            ForEach([0.4, 0.78], id: \.self) { at in
                Capsule().fill(Color(white: 0.84)).frame(width: 146, height: 9).offset(y: -height * at + 6)
            }
            ForEach(-2...2, id: \.self) { index in
                Picket().fill(LinearGradient(colors: [.white, Color(white: 0.9)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 20, height: height - (index.isMultiple(of: 2) ? 0 : 5))
                    .offset(x: CGFloat(index) * pitch)
            }
            figure(.hands, scale).offset(y: size.height - edge - height + 8)
        }
        .frame(width: 168, height: 168, alignment: .bottom)
        .clipped()
    }

    private func figure(_ layer: MascotView.Layer, _ scale: CGFloat) -> some View {
        MascotFigure(mood: mood, layer: layer, animates: false, start: .now, pointScale: scale, character: character, fenceDepth: 38)
    }
}

@main
struct Render {
    @MainActor
    static func main() {
        for character in MascotCharacter.allCases {
            for (ending, mood) in [("", MascotMood.curious), ("Again", .thinking)] {
                for scale in [2, 3] {
                    let name = "Shield\(character.filePrefix)\(ending)"
                    let renderer = ImageRenderer(content: ShieldArt(character: character, mood: mood))
                    renderer.scale = CGFloat(scale)
                    guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { fatalError("no image") }
                    let url = URL(filePath: CommandLine.arguments[1]).appending(path: "\(name).imageset/\(name)@\(scale)x.png")
                    try! png.write(to: url)
                    print(url.lastPathComponent, image.width, image.height)
                }
            }
        }
    }
}
