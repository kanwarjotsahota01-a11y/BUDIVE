import Foundation

/// One BUDIVE desktop tool call.
struct PCAction {
    var tool: String
    var args: [String: Any]
    var label: String

    init(_ tool: String, _ args: [String: Any] = [:], label: String) {
        self.tool = tool
        self.args = args
        self.label = label
    }
}

enum PCCommand {
    case stop
    case observe
    case act(PCAction)
}

/// Routine commands that need no AI, in English, Punjabi and Hindi.
/// Anything it isn't sure about returns nil and goes to the AI planner.
enum CommandParser {
    static func parse(_ input: String) -> PCCommand? {
        let original = clean(input)
        let text = original.lowercased()
        guard !text.isEmpty else { return nil }

        if ["stop", "stop it", "cancel", "ruko", "ruk jao", "band karo", "bas", "ਰੁਕੋ", "ਰੁਕ ਜਾਓ", "ਬੱਸ", "रुको", "रुक जाओ"].contains(text) {
            return .stop
        }
        if ["what's on my screen", "whats on my screen", "what is on my screen", "read my screen", "show my screen",
            "screen te ki hai", "screen pe kya hai", "ਸਕ੍ਰੀਨ ਤੇ ਕੀ ਹੈ", "स्क्रीन पर क्या है"].contains(text) {
            return .observe
        }
        if let fixed = fixed[text] { return .act(fixed) }

        // Dictated or typed text keeps its original capitals.
        if let value = value(in: original, after: ["type ", "likho ", "ਲਿਖੋ ", "लिखो "]) {
            for suffix in [" and press enter", " and hit enter", " te enter dabao"] where value.lowercased().hasSuffix(suffix) {
                let typed = String(value.dropLast(suffix.count))
                return .act(PCAction("type_text", ["text": typed, "press_enter": true], label: "Typing “\(typed)” and Enter"))
            }
            return .act(PCAction("type_text", ["text": value], label: "Typing “\(value)”"))
        }
        if let value = value(in: original, after: ["press ", "dabao ", "ਦਬਾਓ "]) {
            let keys = value.lowercased().replacingOccurrences(of: " plus ", with: "+")
                .replacingOccurrences(of: " ", with: "+")
            return .act(PCAction("hotkey", ["keys": keys], label: "Pressing \(keys)"))
        }
        // Two requests in one sentence need a plan.
        if joiners.contains(where: text.contains) { return nil }

        if let search = search(original) { return .act(search) }
        if let target = openTarget(original) { return .act(open(target)) }
        return nil
    }

    // MARK: Pieces

    private static let joiners = [" and ", " then ", " te ", " ate ", " phir ", " aur ", " ਤੇ ", " ਅਤੇ ", " ਫਿਰ ", " और ", " फिर ", ", "]

    private static let fixed: [String: PCAction] = {
        var map: [String: PCAction] = [:]
        func add(_ names: [String], _ action: PCAction) { names.forEach { map[$0] = action } }
        add(["scroll down", "niche karo", "thalle karo", "ਥੱਲੇ ਕਰੋ", "नीचे करो"], PCAction("scroll", ["direction": "down", "amount": 5], label: "Scrolling down"))
        add(["scroll up", "upar karo", "utte karo", "ਉੱਤੇ ਕਰੋ", "ऊपर करो"], PCAction("scroll", ["direction": "up", "amount": 5], label: "Scrolling up"))
        add(["play", "pause", "play pause", "play video", "pause video"], PCAction("hotkey", ["keys": "playpause"], label: "Play / pause"))
        add(["next song", "next video", "next track"], PCAction("hotkey", ["keys": "media_next"], label: "Next track"))
        add(["previous song", "previous video", "previous track"], PCAction("hotkey", ["keys": "media_prev"], label: "Previous track"))
        add(["mute", "unmute"], PCAction("hotkey", ["keys": "mute"], label: "Mute"))
        add(["volume up", "awaaz vadhao", "awaaz badhao", "ਆਵਾਜ਼ ਵਧਾਓ", "आवाज़ बढ़ाओ"], PCAction("hotkey", ["keys": "volume_up"], label: "Volume up"))
        add(["volume down", "awaaz ghatao", "ਆਵਾਜ਼ ਘਟਾਓ", "आवाज़ घटाओ"], PCAction("hotkey", ["keys": "volume_down"], label: "Volume down"))
        add(["minimize", "minimize window", "minimise", "minimise window"], PCAction("window_control", ["action": "minimize"], label: "Minimizing"))
        add(["maximize", "maximize window", "maximise", "maximise window"], PCAction("window_control", ["action": "maximize"], label: "Maximizing"))
        add(["go back", "back"], PCAction("hotkey", ["keys": "alt+left"], label: "Going back"))
        add(["new tab"], PCAction("hotkey", ["keys": "ctrl+t"], label: "New tab"))
        return map
    }()

    private static let sites: [String: String] = [
        "youtube": "https://www.youtube.com", "ਯੂਟਿਊਬ": "https://www.youtube.com", "यूट्यूब": "https://www.youtube.com",
        "google": "https://www.google.com", "ਗੂਗਲ": "https://www.google.com", "गूगल": "https://www.google.com",
        "gmail": "https://mail.google.com", "github": "https://github.com", "facebook": "https://www.facebook.com",
        "instagram": "https://www.instagram.com", "twitch": "https://www.twitch.tv", "netflix": "https://www.netflix.com",
        "chatgpt": "https://chatgpt.com", "whatsapp web": "https://web.whatsapp.com",
    ]

    private static func clean(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = text.last, ".!?।".contains(last) { text.removeLast() }
        for name in ["budive", "hey budive", "ਬੁਡਾਈਵ", "bu dive"] {
            if text.lowercased().hasPrefix(name) {
                let rest = text.dropFirst(name.count)
                if let next = rest.first, next == " " || next == "," {
                    text = rest.trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
                }
            }
        }
        if text.lowercased().hasPrefix("please ") { text = String(text.dropFirst(7)) }
        return text
    }

    private static func value(in text: String, after prefixes: [String]) -> String? {
        for prefix in prefixes where text.lowercased().hasPrefix(prefix) {
            let value = text.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { return value }
        }
        return nil
    }

    private static func openTarget(_ text: String) -> String? {
        if let value = value(in: text, after: ["open ", "launch ", "start ", "go to "]) { return value }
        let low = text.lowercased()
        for suffix in [" kholo", " khol do", " open karo", " ਖੋਲ੍ਹੋ", " ਖੋਲੋ", " खोलो"] where low.hasSuffix(suffix) {
            let value = text.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { return value }
        }
        return nil
    }

    static func open(_ target: String) -> PCAction {
        let low = target.lowercased()
        if let url = sites[low] { return PCAction("open_url", ["url": url], label: "Opening \(target)") }
        if !target.contains(" "), low.range(of: #"^(https?://)?[a-z0-9-]+(\.[a-z0-9-]+)+(/\S*)?$"#, options: .regularExpression) != nil,
           !low.hasSuffix(".exe") {
            let url = low.hasPrefix("http") ? target : "https://" + target
            return PCAction("open_url", ["url": url], label: "Opening \(target)")
        }
        return PCAction("open_app", ["app": target], label: "Opening \(target)")
    }

    private static func search(_ text: String) -> PCAction? {
        guard var query = value(in: text, after: ["search for ", "search ", "google "]) else { return nil }
        var base = "https://www.google.com/search?q="
        var place = "Google"
        let low = query.lowercased()
        for (suffix, url, name) in [(" on youtube", "https://www.youtube.com/results?search_query=", "YouTube"), (" on google", base, "Google")]
        where low.hasSuffix(suffix) {
            query = String(query.dropLast(suffix.count))
            base = url
            place = name
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return PCAction("open_url", ["url": base + encoded], label: "Searching \(place) for “\(query)”")
    }
}
