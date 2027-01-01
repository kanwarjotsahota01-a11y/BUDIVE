import Foundation

struct ChatTurn: Equatable {
    enum Role: String { case user, assistant }
    var role: Role
    var text: String
    init(_ role: Role, _ text: String) { self.role = role; self.text = text }
}

enum AIError: LocalizedError, Equatable {
    case noKey, badKey, limit, empty, offline, noModel
    case http(Int, String)

    var errorDescription: String? {
        switch self {
        case .noKey: "Add your free Gemini key first."
        case .badKey: "Google didn't accept this key. Copy it again from Google AI Studio."
        case .limit: "You've used up the free Gemini limit for now. Wait a minute and try again. If it still fails, try again tomorrow."
        case .empty: "Gemini sent an empty answer. Try again."
        case .offline: "No internet. Check your connection and try again."
        case .noModel: "This key can't use any free Gemini model right now."
        case .http(let code, let message): message.isEmpty ? "Gemini had a problem (\(code)). Try again." : message
        }
    }
}

/// Google Gemini with the user's own free key.
struct Gemini {
    let key: String
    private static let base = "https://generativelanguage.googleapis.com/v1beta/openai"
    static let keyPage = URL(string: "https://aistudio.google.com/apikey")!

    /// Models Google lists as free of charge, in the order the app tries them.
    static let freeModels = ["gemini-3.8-flash", "gemini-4-hydrogen", "gemini-3.6-flash", "gemini-3.5-flash-lite", "gemini-3.1-flash-lite"]

    /// The free models this key can use.
    func models() async throws -> [String] {
        let json = try await send("/models", nil)
        let found = Self.free(in: (json["data"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String })
        guard !found.isEmpty else { throw AIError.noModel }
        return found
    }

    static func free(in ids: [String]) -> [String] {
        let names = ids.map { $0.hasPrefix("models/") ? String($0.dropFirst(7)) : $0 }
        return freeModels.filter(names.contains)
    }

    /// Asks the first model, and moves on to the next one when a model is busy, used up or retired.
    func reply(system: String, turns: [ChatTurn], models: [String]) async throws -> String {
        var failure = AIError.noModel
        let messages = [["role": "system", "content": system]] + turns.map { ["role": $0.role.rawValue, "content": $0.text] }
        for model in models {
            do {
                let json = try await send("/chat/completions", ["model": model, "messages": messages])
                guard let text = Self.text(from: json) else { throw AIError.empty }
                return text
            } catch let error as AIError where Self.canTryAnother(after: error) {
                failure = error
            }
        }
        throw failure
    }

    static func canTryAnother(after error: AIError) -> Bool {
        switch error {
        case .limit, .empty: true
        case .http(let code, _): code == 404 || code >= 500
        default: false
        }
    }

    static func text(from json: [String: Any]) -> String? {
        let message = (json["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any]
        let text = (message?["content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }

    static func error(status: Int, body: Data) -> AIError {
        // Gemini sometimes wraps its error in a list.
        let parsed = try? JSONSerialization.jsonObject(with: body)
        let root = parsed as? [String: Any] ?? (parsed as? [[String: Any]])?.first
        let message = (root?["error"] as? [String: Any])?["message"] as? String ?? ""
        // A wrong key comes back as 400, not 401.
        if status == 401 || status == 403 || (status == 400 && message.localizedCaseInsensitiveContains("api key")) { return .badKey }
        if status == 429 { return .limit }
        return .http(status, String(message.prefix(300)))
    }

    private func send(_ path: String, _ body: [String: Any]?) async throws -> [String: Any] {
        guard !key.isEmpty else { throw AIError.noKey }
        var request = URLRequest(url: URL(string: Self.base + path)!, timeoutInterval: 90)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) {
            throw AIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Self.error(status: status, body: data) }
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw AIError.empty }
        return json
    }
}
