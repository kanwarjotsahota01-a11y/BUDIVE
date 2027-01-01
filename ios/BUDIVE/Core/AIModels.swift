import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

struct ChatTurn: Codable, Equatable {
    enum Role: String, Codable { case user, assistant }
    var role: Role
    var text: String
    init(_ role: Role, _ text: String) { self.role = role; self.text = text }
}

protocol TextModel {
    /// How much PC screen text fits in one request.
    var screenLimit: Int { get }
    func reply(system: String, turns: [ChatTurn]) async throws -> String
}

enum AIProvider: String, CaseIterable, Identifiable, Codable {
    case apple, gemini, openai, anthropic, openrouter
    var id: String { rawValue }

    var title: String {
        switch self {
        case .apple: "On this iPhone (free)"
        case .gemini: "Google Gemini"
        case .openai: "OpenAI"
        case .anthropic: "Anthropic Claude"
        case .openrouter: "OpenRouter"
        }
    }
    var needsKey: Bool { self != .apple }
    var company: String {
        switch self {
        case .apple: "Apple"
        case .gemini: "Google"
        case .openai: "OpenAI"
        case .anthropic: "Anthropic"
        case .openrouter: "OpenRouter"
        }
    }
    var keyPage: URL? {
        switch self {
        case .apple: nil
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .openai: URL(string: "https://platform.openai.com/api-keys")
        case .anthropic: URL(string: "https://console.anthropic.com/settings/keys")
        case .openrouter: URL(string: "https://openrouter.ai/keys")
        }
    }
    var base: String {
        switch self {
        case .apple: ""
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai"
        case .openai: "https://api.openai.com/v1"
        case .anthropic: "https://api.anthropic.com/v1"
        case .openrouter: "https://openrouter.ai/api/v1"
        }
    }
}

enum AIError: LocalizedError {
    case noKey, noModel, badKey, limit, empty
    case unavailable(String)
    case http(Int, String)

    var errorDescription: String? {
        switch self {
        case .noKey: "Add your AI key in Settings first."
        case .noModel: "Choose an AI model in Settings first."
        case .badKey: "The AI service refused your key. Check it in Settings."
        case .limit: "Your AI account has hit its limit. Wait a little, or check your plan with the AI service."
        case .empty: "The AI sent an empty answer. Try again."
        case .unavailable(let why): why
        case .http(let code, let message): message.isEmpty ? "The AI service had a problem (\(code))." : message
        }
    }
}

/// Gemini, OpenAI, OpenRouter and Claude over their own HTTPS APIs, with the user's own key.
struct CloudModel: TextModel {
    let provider: AIProvider
    let key: String
    let model: String
    var screenLimit: Int { 14_000 }

    func reply(system: String, turns: [ChatTurn]) async throws -> String {
        guard !model.isEmpty else { throw AIError.noModel }
        let messages = turns.map { ["role": $0.role.rawValue, "content": $0.text] }
        let json: [String: Any]
        if provider == .anthropic {
            json = try await send("/messages", ["model": model, "max_tokens": 2048, "system": system, "messages": messages])
        } else {
            json = try await send("/chat/completions", ["model": model, "messages": [["role": "system", "content": system]] + messages])
        }
        guard let text = Self.text(from: json), !text.isEmpty else { throw AIError.empty }
        return text
    }

    static func text(from json: [String: Any]) -> String? {
        if let blocks = json["content"] as? [[String: Any]] {
            return blocks.compactMap { $0["text"] as? String }.joined()
        }
        let message = (json["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any]
        return message?["content"] as? String
    }

    /// The models this key can use, straight from the service, so the list never goes out of date.
    static func models(provider: AIProvider, key: String) async throws -> [String] {
        let client = CloudModel(provider: provider, key: key, model: "")
        let json = try await client.send(provider == .anthropic ? "/models?limit=100" : "/models", nil)
        let ids = (json["data"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        return chatModels(ids, provider: provider)
    }

    static func chatModels(_ ids: [String], provider: AIProvider) -> [String] {
        let skip = ["embed", "image", "tts", "audio", "live", "realtime", "transcribe", "whisper", "dall-e",
                    "moderation", "veo", "imagen", "sora", "robotics", "instruct", "search", "aqa"]
        return ids.map { $0.hasPrefix("models/") ? String($0.dropFirst(7)) : $0 }
            .filter { id in
                if skip.contains(where: id.contains) { return false }
                switch provider {
                case .openai: return id.hasPrefix("gpt") || id.hasPrefix("chat") || id.range(of: #"^o\d"#, options: .regularExpression) != nil
                case .gemini: return id.hasPrefix("gemini") || id.hasPrefix("gemma")
                default: return true
                }
            }
    }

    private func send(_ path: String, _ body: [String: Any]?) async throws -> [String: Any] {
        guard !key.isEmpty else { throw AIError.noKey }
        var request = URLRequest(url: URL(string: provider.base + path)!, timeoutInterval: 90)
        if provider == .anthropic {
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        } else {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let parsed = try? JSONSerialization.jsonObject(with: data)
        guard status == 200 else {
            if status == 401 || status == 403 { throw AIError.badKey }
            if status == 429 { throw AIError.limit }
            // Gemini wraps its error in a list.
            let root = parsed as? [String: Any] ?? (parsed as? [[String: Any]])?.first
            let message = (root?["error"] as? [String: Any])?["message"] as? String ?? ""
            throw AIError.http(status, String(message.prefix(300)))
        }
        guard let json = parsed as? [String: Any] else { throw AIError.empty }
        return json
    }
}

/// Apple's on-device model: free, private and works offline on iPhones with Apple Intelligence.
struct AppleModel: TextModel {
    var screenLimit: Int { 3_500 }

    /// nil when the model is ready, otherwise what the user can do about it.
    static var problem: String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(.appleIntelligenceNotEnabled):
                return "Turn on Apple Intelligence in iPhone Settings to use the free AI, or add your own AI key."
            case .unavailable(.modelNotReady):
                return "Apple's AI model is still downloading. Try again soon, or add your own AI key."
            case .unavailable:
                return "This iPhone doesn't support Apple's free on-device AI. Add your own AI key in Settings. Gemini has a free tier."
            }
        }
        #endif
        return "The free on-device AI needs iOS 26 and an iPhone with Apple Intelligence. Add your own AI key in Settings. Gemini has a free tier."
    }

    func reply(system: String, turns: [ChatTurn]) async throws -> String {
        if let problem = Self.problem { throw AIError.unavailable(problem) }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session = LanguageModelSession(instructions: system)
            // The on-device model has a small memory, so only recent turns are sent.
            let recent = turns.suffix(7).map { turn in
                (turn.role == .user ? "User: " : "BUDIVE: ") + String(turn.text.prefix(turn == turns.last ? 4_500 : 500))
            }
            do {
                return try await session.respond(to: recent.joined(separator: "\n\n")).content
            } catch let error as LanguageModelSession.GenerationError {
                throw AIError.unavailable("The on-device AI couldn't answer that: \(error.localizedDescription)")
            }
        }
        #endif
        throw AIError.empty
    }
}
