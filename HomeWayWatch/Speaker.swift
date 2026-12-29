import AVFoundation

/// Speaks prompts and directions aloud, slowly and clearly.
///
/// RISK TO TEST FIRST: whether watchOS lets the app speak through the watch
/// speaker with the wrist down and the screen off. Try it on a real cellular
/// watch, with and without Do Not Disturb and silent mode. See README.
final class Speaker {
    private let synthesizer = AVSpeechSynthesizer()
    private var sessionConfigured = false

    func speak(_ text: String, interrupt: Bool = false) {
        configureSessionIfNeeded()
        if interrupt { synthesizer.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.42            // a little slower than the default 0.5
        utterance.volume = 1.0
        utterance.voice = AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func configureSessionIfNeeded() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        } catch {
            print("HomeWay: audio category error: \(error)")
        }
        #if os(watchOS)
        session.activate(options: []) { _, _ in }
        #else
        try? session.setActive(true)
        #endif
    }
}
