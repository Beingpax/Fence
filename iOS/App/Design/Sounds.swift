import AVFoundation

/// Ambient, so they respect the silent switch and never stop someone's music.
enum Sounds {
    static func pause() { play("pause") }
    static func reward() { play("reward") }

    private static func play(_ name: String) {
        guard Preference.isOn(Preference.soundsKey), let url = Bundle.main.url(forResource: name, withExtension: "m4a", subdirectory: "Sounds") else { return }
        Task { await Speaker.shared.play(url) }
    }
}

/// Starting an audio session can block, so it stays off the main thread.
private actor Speaker {
    static let shared = Speaker()
    private var player: AVAudioPlayer?

    func play(_ url: URL) {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.volume = 0.8
        player?.play()
    }
}
