//! Conservative exact-match Punjabi commands, including Roman Punjabi.
//! Never translate arbitrary dictated text, fragments or destructive actions.
pub fn interpret(raw: &str) -> Option<String> {
    let clean = raw.trim().trim_end_matches(['.', '!', '?', ',', '।', '॥', '؟'])
        .split_whitespace().collect::<Vec<_>>().join(" ").to_lowercase();
    let command = match clean.as_str() {
        "ਰੁਕੋ" | "ਰੁਕ ਜਾਓ" | "ਸਟਾਪ" | "ਰੁਕੋ ਜੀ" | "ruko" | "ruk jao" | "ruko ji" => "stop",
        "ਠਹਿਰੋ" | "ਇੱਕ ਮਿੰਟ ਰੁਕੋ" | "ਇੱਕ ਸਕਿੰਟ ਰੁਕੋ" | "ik minute ruko" | "ikk mint ruko" => "wait",
        "ਯੂਟਿਊਬ ਖੋਲ੍ਹੋ" | "ਯੂਟਿਊਬ ਖੋਲੋ" | "youtube ਖੋਲ੍ਹੋ" | "youtube kholo" | "youtube khol do" => "open YouTube",
        "ਗੂਗਲ ਖੋਲ੍ਹੋ" | "ਗੂਗਲ ਖੋਲੋ" | "google ਖੋਲ੍ਹੋ" | "google kholo" => "open Google",
        "ਕੈਲਕੁਲੇਟਰ ਖੋਲ੍ਹੋ" | "calculator kholo" | "calculator khol do" => "open Calculator",
        "ਨੋਟਪੈਡ ਖੋਲ੍ਹੋ" | "notepad kholo" | "notepad khol do" => "open Notepad",
        "ਹੇਠਾਂ ਸਕ੍ਰੋਲ ਕਰੋ" | "ਹੇਠਾਂ ਸਕਰੋਲ ਕਰੋ" | "thalle scroll karo" => "scroll down",
        "ਉੱਪਰ ਸਕ੍ਰੋਲ ਕਰੋ" | "ਉੱਪਰ ਸਕਰੋਲ ਕਰੋ" | "utte scroll karo" => "scroll up",
        _ => return None,
    };
    Some(command.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn local_punjabi_commands_are_exact_and_do_not_translate_dictation() {
        assert_eq!(interpret("ਯੂਟਿਊਬ ਖੋਲ੍ਹੋ।").as_deref(), Some("open YouTube"));
        assert_eq!(interpret("Calculator kholo!").as_deref(), Some("open Calculator"));
        assert_eq!(interpret("ਰੁਕੋ ਜੀ").as_deref(), Some("stop"));
        assert_eq!(interpret("ਇੱਕ ਮਿੰਟ ਰੁਕੋ").as_deref(), Some("wait"));
        assert_eq!(interpret("ਸਤਿ ਸ੍ਰੀ ਅਕਾਲ"), None);
        assert_eq!(interpret("ਮੇਰਾ ਮੈਸੇਜ ਲਿਖੋ ਯੂਟਿਊਬ ਖੋਲ੍ਹੋ"), None);
        assert_eq!(interpret("youtube"), None);
    }
}
