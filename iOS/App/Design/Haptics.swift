import CoreHaptics
import UIKit

@MainActor
final class Haptics {
    static let shared = Haptics()

    private var engine: CHHapticEngine?
    private var player: CHHapticAdvancedPatternPlayer?
    private var isOn: Bool { Preference.isOn(Preference.hapticsKey) }

    func breath() {
        play(duration: 5, points: [(0, 0), (1.5, 0.28), (3, 0.55), (4, 0.22), (5, 0)], sharpness: 0.08)
    }

    func locked() {
        play(duration: 0.35, points: [(0, 0.5), (0.35, 0)], sharpness: 0.05, knocks: [(0, 1), (0.09, 0.55), (0.2, 0.25)])
    }
    func filling(for seconds: Double) {
        play(duration: seconds, points: [(0, 0.12), (seconds * 0.55, 0.4), (seconds, 1)], sharpness: 0.35)
    }
    func stop() { try? player?.stop(atTime: CHHapticTimeImmediate) }
    func tap() { if isOn { UIImpactFeedbackGenerator(style: .soft).impactOccurred() } }
    func success() { if isOn { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    func refuse() { if isOn { UINotificationFeedbackGenerator().notificationOccurred(.warning) } }

    private func play(duration: Double, points: [(Double, Float)], sharpness: Float, knocks: [(Double, Float)] = []) {
        guard isOn, CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            if engine == nil {
                engine = try CHHapticEngine()
                engine?.isAutoShutdownEnabled = true
            }
            try engine?.start()
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                .init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: 0, duration: duration)
            let taps = knocks.map { at, strength in
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: strength), .init(parameterID: .hapticSharpness, value: 0.6)], relativeTime: at)
            }
            let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl,
                                               controlPoints: points.map { .init(relativeTime: $0.0, value: $0.1) }, relativeTime: 0)
            player = try engine?.makeAdvancedPlayer(with: CHHapticPattern(events: [event] + taps, parameterCurves: [curve]))
            try player?.start(atTime: CHHapticTimeImmediate)
        } catch {
            Shared.log.error("Haptics: \(error, privacy: .public)")
        }
    }
}
