import SwiftUI

// Stand-ins for the AppKit helpers the Mac app's MascotView.swift uses.

struct OwnRenderLoop<Content: View>: View {
    let running: Bool
    var framesPerSecond: Double = 30
    let frame: (Date) -> Content

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / framesPerSecond, paused: !running)) { frame($0.date) }
    }
}

extension EnvironmentValues {
    @Entry var windowIsVisible = true
}
