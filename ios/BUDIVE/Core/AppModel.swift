import Foundation
import Observation

enum Mode: String, CaseIterable, Identifiable {
    case pc, chat
    var id: String { rawValue }
    var title: String { self == .pc ? "My PC" : "AI Chat" }
}

struct Entry: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case user, reply, step, error }
    var id = UUID()
    var kind: Kind
    var text: String
}

@MainActor @Observable
final class AppModel {
    var mode: Mode = .pc
    private(set) var pcLog: [Entry] = []
    private(set) var chatLog: [Entry] = []
    private(set) var isWorking = false
    private(set) var pc: PCAddress?

    var provider: AIProvider { didSet { defaults.set(provider.rawValue, forKey: "provider"); loadProvider() } }
    private(set) var apiKey = ""
    private(set) var model = ""
    var language: String { didSet { defaults.set(language, forKey: "language") } }
    var speaksReplies: Bool { didSet { defaults.set(speaksReplies, forKey: "speaksReplies"); if !speaksReplies { voiceOut.stop() } } }

    let voice = VoiceInput()
    @ObservationIgnored private let voiceOut = VoiceOutput()
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var workID = UUID()

    init() {
        provider = AIProvider(rawValue: defaults.string(forKey: "provider") ?? "") ?? .apple
        language = defaults.string(forKey: "language") ?? ""
        speaksReplies = defaults.bool(forKey: "speaksReplies")
        pc = Keychain.read("pc").flatMap { try? JSONDecoder().decode(PCAddress.self, from: $0) }
        chatLog = (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: Self.chatFile))) ?? []
        loadProvider()
        #if DEBUG
        loadPreviewIfAsked()
        #endif
    }

    var log: [Entry] { mode == .pc ? pcLog : chatLog }

    // MARK: Settings

    private func loadProvider() {
        apiKey = Keychain.string("key." + provider.rawValue)
        model = defaults.string(forKey: "model." + provider.rawValue) ?? ""
    }

    /// Returns false when iOS refuses to store the key.
    func saveKey(_ key: String) -> Bool {
        let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Keychain.write("key." + provider.rawValue, Data(clean.utf8)) else { return false }
        apiKey = clean
        if clean.isEmpty { chooseModel("") }
        return true
    }

    func chooseModel(_ name: String) {
        model = name
        defaults.set(name, forKey: "model." + provider.rawValue)
    }

    func connect(address: String, code: String) async throws {
        let candidate = try PCAddress(address: address, code: code)
        _ = try await PCClient(address: candidate).call("desktop_status", [:])
        guard Keychain.write("pc", try JSONEncoder().encode(candidate)) else {
            throw PCError.server("iOS couldn't save the connection. Unlock your iPhone and try again.")
        }
        pc = candidate
    }

    func forgetPC() {
        stop()
        Keychain.write("pc", nil)
        pc = nil
    }

    // MARK: Talking

    func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        voiceOut.stop()
        let mode = mode
        add(.user, text, to: mode)
        if mode == .pc, case .stop = CommandParser.parse(text) { return stop() }
        guard !isWorking else { return add(.error, "I'm still working. Tap Stop first.", to: mode) }
        isWorking = true
        let id = UUID()
        workID = id
        work = Task {
            do {
                let answer = mode == .pc ? try await runOnPC(text) : try await chat()
                try Task.checkCancellation()
                add(.reply, answer, to: mode)
                if speaksReplies { voiceOut.speak(answer, language: language) }
            } catch {
                // A stopped task reports itself in `stop()`.
                if !Task.isCancelled, !(error is CancellationError) {
                    add(.error, error.localizedDescription, to: mode)
                }
            }
            if workID == id { isWorking = false }
        }
    }

    func perform(_ action: PCAction) {
        guard !isWorking else { return }
        guard let pc else { return add(.error, PCError.notPaired.localizedDescription, to: .pc) }
        Task {
            do {
                add(.step, action.label, to: .pc)
                _ = try await PCClient(address: pc).act(action)
            } catch { add(.error, error.localizedDescription, to: .pc) }
        }
    }

    /// Stops this phone's task and tells the PC to let go of the mouse and keyboard.
    func stop() {
        voice.stop(send: false)
        voiceOut.stop()
        let wasWorking = isWorking
        work?.cancel()
        workID = UUID()
        isWorking = false
        guard mode == .pc, let pc else {
            if wasWorking { add(.step, "Stopped", to: mode) }
            return
        }
        Task {
            do {
                try await PCClient(address: pc).stop()
                add(.step, "Stopped", to: .pc)
            } catch {
                add(.error, "Couldn't tell your PC to stop. Press Esc on the PC. \(error.localizedDescription)", to: .pc)
            }
        }
    }

    func clear() {
        if mode == .pc { pcLog = [] } else { chatLog = []; saveChat() }
    }

    private func runOnPC(_ text: String) async throws -> String {
        guard let pc else { throw PCError.notPaired }
        let client = PCClient(address: pc)
        switch CommandParser.parse(text) {
        case .act(let action):
            add(.step, action.label, to: .pc)
            let result = try await client.act(action)
            return result.components(separatedBy: "\n").first ?? "Done"
        case .observe:
            return try await client.observe()
        case .stop, nil:
            return try await Planner(pc: client, model: try textModel()).run(task: text) { [weak self] step in
                self?.add(.step, step, to: .pc)
            }
        }
    }

    private func chat() async throws -> String {
        let turns = chatLog.filter { $0.kind == .user || $0.kind == .reply }.suffix(20)
            .map { ChatTurn($0.kind == .user ? .user : .assistant, $0.text) }
        // Some services refuse a conversation that opens with the assistant.
        let opening = turns.drop { $0.role == .assistant }
        return try await textModel().reply(system: Self.chatInstructions, turns: Array(opening))
    }

    private func textModel() throws -> TextModel {
        if provider == .apple {
            if let problem = AppleModel.problem { throw AIError.unavailable(problem) }
            return AppleModel()
        }
        guard !apiKey.isEmpty else { throw AIError.noKey }
        guard !model.isEmpty else { throw AIError.noModel }
        return CloudModel(provider: provider, key: apiKey, model: model)
    }

    private static let chatInstructions = """
    You are BUDIVE, a friendly assistant on the user's iPhone. Answer in the language the user writes in, \
    including Punjabi and Hindi in Roman letters. Keep answers short and clear. In this chat you cannot control \
    the phone or PC. If the user asks for that, tell them to switch to the My PC tab. Say so when you are not sure.
    """

    private func add(_ kind: Entry.Kind, _ text: String, to mode: Mode) {
        let entry = Entry(kind: kind, text: text)
        if mode == .pc {
            pcLog = Array((pcLog + [entry]).suffix(200))
        } else {
            chatLog = Array((chatLog + [entry]).suffix(200))
            saveChat()
        }
    }

    private static var chatFile: URL { URL.applicationSupportDirectory.appending(path: "chat.json") }
    private func saveChat() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(chatLog).write(to: Self.chatFile, options: [.atomic, .completeFileProtection])
    }

    #if DEBUG
    private(set) var previewSettings = false
    /// Sample content for screenshots made by the build: `-preview pc|chat|settings`.
    private func loadPreviewIfAsked() {
        guard let screen = defaults.string(forKey: "preview") else { return }
        previewSettings = screen == "settings"
        mode = screen == "chat" ? .chat : .pc
        pc = screen == "empty" ? nil : try? PCAddress(address: "192.168.1.20", code: "ABCDEFGH23456789")
        if screen == "pc" {
            pcLog = [Entry(kind: .user, text: "YouTube kholo"), Entry(kind: .step, text: "Opening YouTube"),
                     Entry(kind: .reply, text: "Opened youtube.com"), Entry(kind: .user, text: "Search Punjabi songs and play the first one"),
                     Entry(kind: .step, text: "Searching for Punjabi songs"), Entry(kind: .step, text: "Opening the first video"),
                     Entry(kind: .reply, text: "The first video is playing on your PC.")]
        }
        if screen == "chat" {
            chatLog = [Entry(kind: .user, text: "Sat sri akal! Tu ki kar sakda?"),
                       Entry(kind: .reply, text: "Sat sri akal! Main tere sawaalan de jawab de sakda haan, likhan vich madad kar sakda haan, te ideas de sakda haan.")]
        }
    }
    #endif
}
