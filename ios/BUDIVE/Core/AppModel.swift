import Foundation
import Observation

struct Entry: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case user, reply, step, error }
    var id = UUID()
    var kind: Kind
    var text: String
}

@MainActor @Observable
final class AppModel {
    private(set) var log: [Entry] = []
    private(set) var isWorking = false
    private(set) var hasKey = false
    /// The free models this key can use. Empty until Google has been asked.
    private(set) var models: [String] = []

    /// Empty means BUDIVE picks.
    var chosenModel: String { didSet { defaults.set(chosenModel, forKey: "geminiModel") } }
    var language: String { didSet { defaults.set(language, forKey: "language") } }
    var speaksReplies: Bool { didSet { defaults.set(speaksReplies, forKey: "speaksReplies"); if !speaksReplies { voiceOut.stop() } } }

    let voice = VoiceInput()
    @ObservationIgnored private var key = ""
    @ObservationIgnored private let voiceOut = VoiceOutput()
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var workID = UUID()

    init() {
        chosenModel = defaults.string(forKey: "geminiModel") ?? ""
        language = defaults.string(forKey: "language") ?? ""
        speaksReplies = defaults.bool(forKey: "speaksReplies")
        key = Keychain.string(Self.keyName)
        hasKey = !key.isEmpty
        log = (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: Self.chatFile))) ?? []
        // Version 1.0.0 could store a PC connection, which is no longer used.
        Keychain.write("pc", nil)
        #if DEBUG
        loadPreviewIfAsked()
        #endif
    }

    // MARK: Key

    /// Checks the key with Google before keeping it.
    func saveKey(_ raw: String) async throws {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = try await Gemini(key: clean).models()
        guard Keychain.write(Self.keyName, Data(clean.utf8)) else {
            throw AIError.http(0, "iOS couldn't save the key. Unlock your iPhone and try again.")
        }
        key = clean
        models = found
        hasKey = true
    }

    func removeKey() {
        stop()
        Keychain.write(Self.keyName, nil)
        key = ""
        models = []
        chosenModel = ""
        hasKey = false
    }

    func loadModels() async throws {
        guard hasKey, models.isEmpty else { return }
        models = try await Gemini(key: key).models()
    }

    // MARK: Talking

    func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isWorking else { return }
        voiceOut.stop()
        add(.user, text)
        isWorking = true
        let id = UUID()
        workID = id
        work = Task {
            do {
                let answer = try await ask()
                try Task.checkCancellation()
                add(.reply, answer)
                if speaksReplies { voiceOut.speak(answer, language: language) }
            } catch {
                // A stopped task reports itself in `stop()`.
                if !Task.isCancelled, !(error is CancellationError) { add(.error, error.localizedDescription) }
            }
            if workID == id { isWorking = false }
        }
    }

    func stop() {
        voice.stop(send: false)
        voiceOut.stop()
        guard isWorking else { return }
        work?.cancel()
        workID = UUID()
        isWorking = false
        add(.step, "Stopped")
    }

    func clear() {
        voiceOut.stop()
        log = []
        save()
    }

    private func ask() async throws -> String {
        guard hasKey else { throw AIError.noKey }
        let turns = log.filter { $0.kind == .user || $0.kind == .reply }.suffix(20)
            .map { ChatTurn($0.kind == .user ? .user : .assistant, $0.text) }
        try await loadModels()
        let order = Self.order(chosen: chosenModel, available: models)
        return try await Gemini(key: key).reply(system: Self.instructions, turns: Self.opening(turns), models: order)
    }

    static func order(chosen: String, available: [String]) -> [String] {
        available.contains(chosen) ? [chosen] + available.filter { $0 != chosen } : available
    }

    /// A conversation has to open with the user.
    static func opening(_ turns: [ChatTurn]) -> [ChatTurn] { Array(turns.drop { $0.role == .assistant }) }

    private static let instructions = """
    You are BUDIVE, a friendly assistant on the user's iPhone. Answer in the language the user writes in, \
    including Punjabi and Hindi in Roman letters. Keep answers short and clear, in plain text without Markdown. \
    You can only chat: you can't open apps, control devices or look things up live. Say so when you are not sure.
    """

    private func add(_ kind: Entry.Kind, _ text: String) {
        log = Array((log + [Entry(kind: kind, text: text)]).suffix(200))
        save()
    }

    private static let keyName = "key.gemini"
    private static var chatFile: URL { URL.applicationSupportDirectory.appending(path: "chat.json") }
    private func save() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(log).write(to: Self.chatFile, options: [.atomic, .completeFileProtection])
    }

    #if DEBUG
    private(set) var previewSettings = false
    /// Sample content for screenshots made by the build: `-preview setup|home|chat|settings`.
    private func loadPreviewIfAsked() {
        guard let screen = defaults.string(forKey: "preview") else { return }
        previewSettings = screen == "settings"
        hasKey = screen != "setup"
        models = hasKey ? Gemini.freeModels : []
        log = screen != "chat" ? [] : [
            Entry(kind: .user, text: "Sat sri akal! Tu ki kar sakda?"),
            Entry(kind: .reply, text: "Sat sri akal! Main tere sawaalan de jawab de sakda haan, likhan vich madad kar sakda haan, te ideas de sakda haan."),
            Entry(kind: .user, text: "Give me 3 titles for my GTA stream"),
            Entry(kind: .reply, text: "1. Los Santos Chaos: LIVE\n2. 5 Stars, Zero Regrets\n3. Can I Survive One Hour in GTA?"),
        ]
    }
    #endif
}
