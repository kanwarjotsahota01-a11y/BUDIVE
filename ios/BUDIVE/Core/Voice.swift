import AVFoundation
import Observation
import Speech

/// Listens through the mic, shows live text, and sends it after a short silence.
@MainActor @Observable
final class VoiceInput {
    private(set) var isListening = false
    private(set) var transcript = ""
    var problem: String?

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var silence: Task<Void, Never>?
    @ObservationIgnored private var onFinish: ((String) -> Void)?

    static var languages: [Locale] {
        SFSpeechRecognizer.supportedLocales().sorted { name($0) < name($1) }
    }
    static func name(_ locale: Locale) -> String {
        Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }

    func start(language: String, onFinish: @escaping (String) -> Void) async {
        guard !isListening else { return }
        problem = nil
        guard await Self.askSpeech() == .authorized, await AVAudioApplication.requestRecordPermission() else {
            problem = "Allow Microphone and Speech Recognition for BUDIVE in iPhone Settings."
            return
        }
        let chosen = language.isEmpty ? SFSpeechRecognizer() : SFSpeechRecognizer(locale: Locale(identifier: language))
        guard let recognizer = chosen ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else {
            problem = "Speech recognition isn't available right now for this language."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw CocoaError(.featureUnsupported) }
            Self.tap(input, format: format, into: request)
            engine.prepare()
            try engine.start()
            self.request = request
            self.onFinish = onFinish
            transcript = ""
            isListening = true
            waitForSilence(seconds: 6)
            task = Self.recognize(recognizer, request) { [weak self] text, ended in
                Task { @MainActor in self?.update(text, ended: ended) }
            }
        } catch {
            problem = "The microphone couldn't start. Close other apps that use it and try again."
            teardown()
        }
    }

    /// Stops listening. `send` decides whether the heard text is used.
    func stop(send: Bool) {
        guard isListening else { return }
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let finish = onFinish
        teardown()
        if send, !text.isEmpty { finish?(text) }
    }

    private func update(_ text: String?, ended: Bool) {
        guard isListening else { return }
        if let text, text != transcript {
            transcript = text
            waitForSilence(seconds: 1.6)
        }
        if ended { stop(send: true) }
    }

    private func waitForSilence(seconds: Double) {
        silence?.cancel()
        silence = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.stop(send: true) }
        }
    }

    private func teardown() {
        silence?.cancel()
        isListening = false
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        onFinish = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // These callbacks arrive on background threads, so they are made outside the main actor.
    nonisolated private static func askSpeech() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
    }
    nonisolated private static func tap(_ input: AVAudioInputNode, format: AVAudioFormat, into request: SFSpeechAudioBufferRecognitionRequest) {
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
    }
    nonisolated private static func recognize(
        _ recognizer: SFSpeechRecognizer, _ request: SFSpeechAudioBufferRecognitionRequest,
        _ update: @escaping @Sendable (String?, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            update(result?.bestTranscription.formattedString, error != nil || result?.isFinal == true)
        }
    }
}

@MainActor
final class VoiceOutput {
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ text: String, language: String) {
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        let utterance = AVSpeechUtterance(string: String(text.prefix(600)))
        if !language.isEmpty { utterance.voice = AVSpeechSynthesisVoice(language: language.replacingOccurrences(of: "_", with: "-")) }
        synthesizer.speak(utterance)
    }
    func stop() { synthesizer.stopSpeaking(at: .immediate) }
}
