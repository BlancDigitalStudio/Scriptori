import AVFoundation
import Observation
import ScriptoriKit

/// Meditative audio layer: procedurally generated soundscapes (soft rain, waves, wind; no
/// assets needed) and on-demand verse voiceover.
@Observable
@MainActor
final class AmbientAudioService {
    /// The reader's chosen soundscape (saved in their preferences).
    private(set) var sound: AmbientSound = .off
    /// Soundscapes only play once the reader has started reading this session, so opening
    /// the app is silent until they swipe into a chapter.
    private(set) var isReading = false
    /// Reference of the card being read aloud, e.g. "Genesis 1:1–3", while speech is playing.
    private(set) var speakingReference: String?
    /// The reader turned Listen on and hasn't tapped Stop: each card they swipe to is read aloud.
    private(set) var isListening = false

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var noiseNode: AVAudioSourceNode?
    @ObservationIgnored private var fadeTask: Task<Void, Never>?
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let speechDelegate = SpeechDelegate()
    @ObservationIgnored private var currentUtterance: AVSpeechUtterance?
    /// How Listen sounds (saved in the reader's preferences).
    private(set) var narration: NarrationMode = .gentle
    /// Bumped by every new reading, so one waiting for the old voice to stop gives way to a newer one.
    @ObservationIgnored private var speechGeneration = 0

    init() {
        synthesizer.delegate = speechDelegate
        // Only the card being read now counts: the end of an earlier card is reported late,
        // after the next one has started, and must not mark that one as finished.
        speechDelegate.onFinish = { [weak self] finished in
            guard let self, let current = self.currentUtterance, ObjectIdentifier(current) == finished else { return }
            self.currentUtterance = nil
            self.speakingReference = nil
        }
    }

    /// Remembers the reader's choice; it plays right away only if they're already reading.
    func setSound(_ newValue: AmbientSound) {
        guard newValue != sound else { return }
        stopSoundscape()
        sound = newValue
        if newValue != .off, isReading { play(newValue) }
    }

    /// Called when the reader swipes onto a verse card: starts the chosen soundscape.
    func beginReading() {
        guard !isReading else { return }
        isReading = true
        if sound != .off { play(sound) }
    }

    /// Brings the saved soundscape back after the app returns from the background, where the
    /// system may have stopped the audio engine (interruptions, route changes, long suspension).
    func resumeIfNeeded() {
        guard isReading, sound != .off else { return }
        if noiseNode == nil {
            play(sound)
        } else if !engine.isRunning {
            activateSession()
            try? engine.start()
            fade(to: 0.35)
        }
    }

    /// Stops everything and forgets the session (sign-out).
    func reset() {
        stopSoundscape()
        stopListening()
        sound = .off
        isReading = false
    }

    private func play(_ sound: AmbientSound) {
        guard noiseNode == nil else { return }
        activateSession()
        startSoundscape(sound)
    }

    func isSpeaking(_ reference: String) -> Bool {
        speakingReference == reference
    }

    /// Listen on a card, in the voice it's set to. Listen keeps reading each new card aloud until
    /// it's turned off. Calling it again (say after a voice change) reads the card again in the
    /// current voice.
    func listen(_ verses: [BibleVerse], reference: String) {
        isListening = true
        speak(verses, reference: reference)
    }

    /// The reader moved to another card: read it aloud if Listen is on, otherwise stay quiet.
    /// `verses` is `nil` for cards without verses (themes, checkpoints, the reflection).
    func cardChanged(to verses: [BibleVerse]?, reference: String?) {
        if isListening, let verses, let reference {
            speak(verses, reference: reference)
        } else {
            stopSpeaking()
        }
    }

    /// Stop was tapped, or the reader left the feed: no more reading aloud until Listen again.
    func stopListening() {
        isListening = false
        stopSpeaking()
    }

    /// Remembers the voice. Nothing plays here: see `sample`.
    func setNarration(_ mode: NarrationMode) {
        narration = mode
    }

    func speak(_ verses: [BibleVerse], reference: String) {
        activateSession()
        let style = Self.style(for: narration)
        let voice = Self.bestVoice(for: style)
        let all = Self.phrases(of: verses.map(\.text).joined(separator: " "), style: style)
        speechGeneration += 1
        let generation = speechGeneration
        // A voice that is still talking is given a moment to stop before the next one starts;
        // starting at the same instant can leave the new one silent.
        let wasSpeaking = synthesizer.isSpeaking
        synthesizer.stopSpeaking(at: .immediate)
        var last: AVSpeechUtterance?
        let utterances = all.map { phrase -> AVSpeechUtterance in
            let utterance = AVSpeechUtterance(string: phrase.text)
            utterance.voice = voice
            utterance.rate = style.rate
            // A question is read a touch higher.
            utterance.pitchMultiplier = style.pitch + (phrase.text.hasSuffix("?") ? 0.04 : 0)
            utterance.postUtteranceDelay = phrase.pause
            last = utterance
            return utterance
        }
        // Reading is over once the last phrase is: the earlier ones finish while it still plays.
        currentUtterance = last
        speakingReference = last == nil ? nil : reference
        guard !utterances.isEmpty else { return }
        Task { @MainActor in
            if wasSpeaking { try? await Task.sleep(for: .milliseconds(150)) }
            guard generation == speechGeneration, currentUtterance != nil else { return }
            for utterance in utterances { synthesizer.speak(utterance) }
        }
    }

    // MARK: Voices

    private struct VoiceStyle {
        /// Voices that suit the mode, best first. Any English voice of the right gender stands in.
        let names: [String]
        let gender: AVSpeechSynthesisVoiceGender
        /// Accents to prefer, best first.
        let languages: [String]
        let rate: Float
        let pitch: Float
        /// Rest after a sentence, and after a clause inside one.
        let sentencePause: TimeInterval
        let clausePause: TimeInterval
    }

    private nonisolated static func style(for mode: NarrationMode) -> VoiceStyle {
        switch mode {
        case .gentle:
            VoiceStyle(names: ["Ava", "Allison", "Samantha", "Susan", "Zoe", "Nicky"], gender: .female, languages: ["en-US", "en-AU"],
                       rate: 0.43, pitch: 1.0, sentencePause: 0.4, clausePause: 0.15)
        case .conversational:
            VoiceStyle(names: ["Evan", "Nathan", "Aaron", "Tom", "Alex"], gender: .male, languages: ["en-US"],
                       rate: 0.5, pitch: 1.0, sentencePause: 0.22, clausePause: 0.08)
        }
    }

    /// The most natural voice installed for the style. Premium and enhanced voices (downloaded in
    /// Settings › Accessibility › Spoken Content › Voices) sound far more human than the compact
    /// ones, so they win within a gender; the style's own favourites and accents break ties.
    private nonisolated static func bestVoice(for style: VoiceStyle) -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            // The robotic novelty and Eloquence voices are never used.
            $0.language.hasPrefix("en") && !$0.identifier.contains("eloquence") && !$0.identifier.contains("speech.synthesis")
        }
        func score(_ voice: AVSpeechSynthesisVoice) -> Int {
            var total = voice.quality.rawValue * 100
            if voice.gender == style.gender { total += 1000 }
            if let index = style.names.firstIndex(of: voice.name) { total += 40 - index }
            if let index = style.languages.firstIndex(of: voice.language) { total += 30 - index * 5 }
            return total
        }
        return voices.max { score($0) < score($1) } ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    /// The text cut into phrases at sentence ends and at semicolons and colons, each with the
    /// rest that follows it, so the voice breathes where a person would.
    private nonisolated static func phrases(of text: String, style: VoiceStyle) -> [(text: String, pause: TimeInterval)] {
        var result: [(String, TimeInterval)] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard let sentence else { return }
            var clauses: [String] = []
            var current = ""
            for character in sentence {
                current.append(character)
                if character == ";" || character == ":" {
                    clauses.append(current)
                    current = ""
                }
            }
            if !current.trimmingCharacters(in: .whitespaces).isEmpty { clauses.append(current) }
            for (index, clause) in clauses.enumerated() {
                let trimmed = clause.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                result.append((trimmed, index == clauses.count - 1 ? style.sentencePause : style.clausePause))
            }
        }
        return result.isEmpty ? [(text, style.sentencePause)] : result
    }

    private func stopSpeaking() {
        speechGeneration += 1
        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        speakingReference = nil
    }

    private func activateSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func startSoundscape(_ sound: AmbientSound) {
        let format = engine.outputNode.inputFormat(forBus: 0)
        guard let node = Self.makeNode(for: sound, sampleRate: format.sampleRate) else { return }
        let monoFormat = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: monoFormat)
        engine.mainMixerNode.outputVolume = 0
        noiseNode = node
        try? engine.start()
        fade(to: 0.35)
    }

    private func fade(to volume: Float) {
        fadeTask?.cancel()
        fadeTask = Task { @MainActor in
            for step in 1...20 {
                guard !Task.isCancelled else { return }
                engine.mainMixerNode.outputVolume = volume * Float(step) / 20
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func stopSoundscape() {
        fadeTask?.cancel()
        fadeTask = nil
        guard let noiseNode else { return }
        engine.mainMixerNode.outputVolume = 0
        engine.stop()
        engine.detach(noiseNode)
        self.noiseNode = nil
    }

    // MARK: Soundscapes

    private final class NoiseState: @unchecked Sendable {
        var low: Float = 0
        var lowFast: Float = 0
        var phase: Double = 0
        var phase2: Double = 0
    }

    private nonisolated static func makeNode(for sound: AmbientSound, sampleRate: Double) -> AVAudioSourceNode? {
        let render: (NoiseState, Float) -> Float
        let step = 2 * Double.pi / sampleRate
        switch sound {
        case .off:
            return nil
        case .rain:
            // Brown-ish noise with slow amplitude drift, which reads as gentle rainfall.
            render = { state, white in
                state.low = (state.low + 0.02 * white) / 1.02
                state.phase += step * 0.07
                let swell = Float(0.75 + 0.25 * sin(state.phase))
                return (state.low * 3.2 + white * 0.035) * swell
            }
        case .waves:
            // Deep rumble that swells and recedes every ~9 s, with a hiss of foam at each crest.
            render = { state, white in
                state.low += 0.012 * (white - state.low)
                state.lowFast += 0.12 * (white - state.lowFast)
                state.phase += step / 9
                state.phase2 += step / 23
                let cycle = Float(0.5 - 0.5 * cos(state.phase))
                let variation = Float(0.8 + 0.2 * sin(state.phase2))
                let crest: Float = pow(cycle, 2.2) * variation
                let rumble: Float = state.low * 4.5 * (0.2 + 0.8 * crest)
                let foam: Float = state.lowFast * 0.5 * crest * crest
                return rumble + foam
            }
        case .wind:
            // Filtered noise whose brightness and loudness wander in slow, overlapping gusts.
            render = { state, white in
                state.phase += step / 7
                state.phase2 += step / 2.9
                let swell = Float(0.5 + 0.5 * sin(state.phase))
                let flutter = Float(0.65 + 0.35 * sin(state.phase2))
                let gust: Float = swell * flutter
                let cutoff: Float = 0.004 + 0.03 * gust
                state.low += cutoff * (white - state.low)
                let loudness: Float = 0.09 * (0.35 + 0.65 * gust)
                return state.low / cutoff.squareRoot() * loudness
            }
        }

        let state = NoiseState()
        return AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let sample = render(state, Float.random(in: -1...1))
                for buffer in buffers {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                }
            }
            return noErr
        }
    }
}

private final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    @MainActor var onFinish: ((ObjectIdentifier) -> Void)?


    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let finished = ObjectIdentifier(utterance)
        Task { @MainActor in self.onFinish?(finished) }
    }
}
