//! Explicit opt-in, per-user Windows provisioning for local voice/vision.
use anyhow::{Context, Result, ensure};
use budive_core::{AppConfig, ProviderKind, ReasoningEffort, SpeechModel};
use budive_core::config::WhisperLanguage;
use budive_voice::TranscribeEngine;
use std::{io::{self, Write}, os::windows::process::CommandExt, path::{Path, PathBuf}, process::{Command, Stdio}, time::Duration};

const MODEL: &str = "qwen2.5vl:3b";
const ENDPOINT: &str = "http://127.0.0.1:11434";
const ACCOUNT: &str = "BUDIVE Local PC";

pub fn is_full_setup(path: &Path) -> bool {
    path.file_name().and_then(|s| s.to_str()).is_some_and(|s|
        s.eq_ignore_ascii_case("BUDIVE-Full-PC-Setup.exe") ||
        s.to_ascii_lowercase().starts_with("budive-full-pc-setup ("))
}

pub fn confirm() -> Result<bool> {
    println!("BUDIVE full PC setup (Windows x64)\n");
    println!("Installs BUDIVE for your account, downloads Ollama and local vision/speech models.");
    println!("Several GB of disk and an internet connection are needed once.");
    println!("Enables Punjabi microphone listening while BUDIVE runs, and real mouse control.");
    println!("Say BUDIVE followed by your command. Say Stop or press Escape to cancel.");
    println!("Review prompts and human mouse takeover remain on; cloud accounts are preserved.");
    print!("Enter Y to continue (anything else cancels): ");
    io::stdout().flush()?;
    let mut answer = String::new();
    io::stdin().read_line(&mut answer)?;
    Ok(answer.trim().eq_ignore_ascii_case("y"))
}

fn checked_config() -> Result<AppConfig> {
    let path = AppConfig::config_path();
    if path.exists() {
        let raw = std::fs::read_to_string(&path).context("Cannot read existing configuration")?;
        serde_json::from_str::<AppConfig>(&raw).context("Existing config is invalid. No settings were overwritten.")?;
    }
    Ok(AppConfig::load())
}

fn configure_profile(cfg: &mut AppConfig, always_listen: bool, mouse_control: bool) -> Result<()> {
    let kind = ProviderKind::OpenAiByok;
    let existing = cfg.accounts.iter().find(|a| a.kind == kind && a.name.starts_with(ACCOUNT) && a.api.is_local_ollama()).map(|a| a.id);
    if let Some(id) = existing {
        cfg.select_account(kind, Some(id), MODEL);
    } else {
        let mut name = ACCOUNT.to_string();
        let mut i = 2;
        while cfg.accounts.iter().any(|a| a.kind == kind && a.name.eq_ignore_ascii_case(&name)) {
            name = format!("{ACCOUNT} {i}");
            i += 1;
        }
        cfg.add_account(kind, &name, MODEL)?;
    }
    cfg.api_mut().openai_base_url = format!("{ENDPOINT}/v1");
    cfg.model = MODEL.into();
    cfg.reasoning_effort = ReasoningEffort::None;
    cfg.save_model();
    // Avoid loading competing GPU models on small laptops.
    cfg.ultra_fast_mode = false;
    cfg.local_reflex_enabled = false;
    cfg.onejev_enabled = false;
    // Jev voice/navigation options are Linux-only and absent on Windows.
    cfg.realtime_mode = false;
    cfg.speculative_thought_nav = false;
    cfg.streaming_execution = true;
    cfg.animate_cursor = true;
    cfg.cursor_glide_ms = 100;
    cfg.pointer_independent_mode = !mouse_control;
    cfg.human_override_enabled = true;
    cfg.confirm_dialog_enabled = true;
    cfg.dom_event_steering = true;
    cfg.set_of_mark_enabled = true;
    cfg.hide_notch = false;
    cfg.hotkeys.hold_to_talk = false;
    for app in budive_core::default_excluded_apps() {
        if !cfg.excluded_apps.contains(&app) { cfg.excluded_apps.push(app); }
    }
    cfg.voice.enabled = true;
    cfg.voice.whisper_language = WhisperLanguage::Punjabi;
    cfg.voice.always_listening = always_listen;
    cfg.voice.addressed_commands_only = always_listen;
    cfg.voice.n_threads = 4;
    cfg.voice.use_vulkan = false;
    cfg.voice.vad_silence_ms = 900;
    Ok(())
}

fn find_ollama() -> Option<PathBuf> {
    let default = std::env::var_os("LOCALAPPDATA").map(PathBuf::from)
        .map(|p| p.join("Programs").join("Ollama").join("ollama.exe"));
    default.into_iter()
        .chain(std::env::var_os("PATH").into_iter().flat_map(|p| std::env::split_paths(&p).collect::<Vec<_>>()).map(|p| p.join("ollama.exe")))
        .find(|p| p.is_absolute() && p.is_file())
}

fn install_ollama() -> Result<PathBuf> {
    if let Some(path) = find_ollama() { return Ok(path); }
    println!("Installing Ollama through Windows Package Manager...");
    // Official package ID, no downloaded scripts or arbitrary elevation.
    let status = Command::new("winget.exe")
        .args(["install", "--id", "Ollama.Ollama", "--exact", "--source", "winget",
               "--accept-package-agreements", "--accept-source-agreements", "--disable-interactivity"])
        .status().context("Windows Package Manager is unavailable; install Ollama from https://ollama.com/download and retry.")?;
    find_ollama().with_context(|| format!("Ollama not found after WinGet ({status}). Install from https://ollama.com/download and retry."))
}

fn client() -> Result<reqwest::Client> {
    Ok(reqwest::Client::builder().no_proxy().redirect(reqwest::redirect::Policy::none())
        .timeout(Duration::from_secs(4)).build()?)
}

async fn server_ready(client: &reqwest::Client) -> bool {
    let Ok(resp) = client.get(format!("{ENDPOINT}/api/version")).send().await else { return false; };
    if !resp.status().is_success() { return false; }
    resp.json::<serde_json::Value>().await.ok().and_then(|v| v["version"].as_str().map(str::to_owned)).is_some()
}

async fn model_ready(client: &reqwest::Client) -> bool {
    let Ok(resp) = client.get(format!("{ENDPOINT}/api/tags")).send().await else { return false; };
    if !resp.status().is_success() { return false; }
    let Ok(v) = resp.json::<serde_json::Value>().await else { return false; };
    v["models"].as_array().is_some_and(|models| models.iter().any(|m| m["name"].as_str() == Some(MODEL)))
}

async fn provision_local_model() -> Result<()> {
    let exe = install_ollama()?;
    let client = client()?;
    if !server_ready(&client).await {
        Command::new(&exe).arg("serve")
            .env("OLLAMA_HOST", "127.0.0.1:11434").env("OLLAMA_NO_CLOUD", "1")
            .creation_flags(0x08000000).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null())
            .spawn().context("Could not start local Ollama server")?;
        for _ in 0..30 {
            tokio::time::sleep(Duration::from_secs(1)).await;
            if server_ready(&client).await { break; }
        }
    }
    ensure!(server_ready(&client).await, "Ollama is not responding on localhost. Start Ollama and retry.");
    if !model_ready(&client).await {
        println!("Downloading local {MODEL} vision model...");
        let status = Command::new(&exe).args(["pull", MODEL])
            .env("OLLAMA_HOST", "127.0.0.1:11434").env("OLLAMA_NO_CLOUD", "1")
            .status().context("Could not download the local vision model")?;
        ensure!(status.success(), "Ollama model download failed; retry after checking internet and free disk space.");
    }
    ensure!(model_ready(&client).await, "Local vision model is missing after download");
    Ok(())
}

pub async fn run(install: bool, always_listen: bool, mouse_control: bool, launch: bool) -> Result<()> {
    let path = AppConfig::config_path();
    let instance = crate::instance::claim(&path).context("Quit the running BUDIVE from its tray and retry setup.")?;
    let mut cfg = checked_config()?;
    println!("1/4 Checking and downloading local vision AI...");
    provision_local_model().await?;
    println!("2/4 Downloading and verifying Punjabi speech pack...");
    let dir = crate::install::models_folder()?;
    let mut last = 255;
    crate::install::download(&dir, SpeechModel::WhisperUrdu, |pct| {
        if pct != last && pct % 10 == 0 { println!("Voice pack: {pct}%"); last = pct; }
    }).await?;
    crate::install::configure(&mut cfg.voice, &dir, SpeechModel::WhisperUrdu);
    configure_profile(&mut cfg, always_listen, mouse_control)?;
    let _engine = TranscribeEngine::load_for_voice(&cfg.voice).context("Downloaded speech runtime could not load")?;
    drop(_engine);
    println!("3/4 Applying your local PC profile...");
    let source = std::env::current_exe()?;
    let target = if install {
        let target = crate::package::installed_path()?;
        if source.canonicalize().ok() != target.canonicalize().ok() || !target.is_file() {
            // COM shortcut creation must run on an ordinary synchronous thread.
            tokio::task::spawn_blocking(move || crate::package::setup(&source, false)).await??;
        }
        target
    } else { source };
    if path.is_file() {
        let stamp = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_millis();
        std::fs::copy(&path, path.with_file_name(format!("config.backup.{stamp}.json")))?;
    }
    cfg.save()?;
    std::fs::write(path.with_file_name("welcome-v1"), b"done")?;
    println!("4/4 Ready. Local model: {MODEL}; speech: Punjabi; always listening: {always_listen}; real mouse: {mouse_control}.");
    println!("No cloud API key required. Say BUDIVE, Calculator kholo. Stop/Escape cancels.");
    if launch {
        instance.release();
        crate::package::launch_app(&target)?;
    }
    Ok(())
}

pub async fn check(mic: bool, screen: bool) -> Result<()> {
    let cfg = checked_config()?;
    ensure!(cfg.provider == ProviderKind::OpenAiByok && cfg.api().is_local_ollama(), "Selected account is not local Ollama.");
    ensure!(cfg.model == MODEL, "Expected local model {MODEL}; selected {}", cfg.model);
    let client = client()?;
    ensure!(server_ready(&client).await && model_ready(&client).await, "Local Ollama or {MODEL} is not ready.");
    println!("PASS: local model available, no remote API call");
    let _engine = TranscribeEngine::load_for_voice(&cfg.voice)?;
    println!("PASS: speech runtime loaded; language {:?}", cfg.voice.whisper_language);
    println!("Listening on startup: {}; address required: {}; human override: {}; review prompts: {}",
        cfg.voice.always_listening, cfg.voice.addressed_commands_only, cfg.human_override_enabled, cfg.confirm_dialog_enabled);
    if mic {
        println!("Speak now for the microphone level check...");
        println!("{}", budive_voice::probe_microphone(1500)?);
    }
    if screen {
        use budive_cursor::screenshot::{capture_screenshot, ScreenResolution, ScreenshotScope};
        let shot = capture_screenshot(ScreenResolution::P96, ScreenshotScope::Screen, &[])?;
        println!("PASS: screen capture {}x{}; no pixels saved or uploaded", shot.img_width, shot.img_height);
    }
    Ok(())
}

#[test]
fn local_profile_preserves_cloud_account() -> Result<()> {
    let mut cfg = AppConfig::default();
    cfg.add_account(ProviderKind::OpenAiByok, "Existing cloud", "gpt-4o")?;
    cfg.api_mut().openai_api_key = "test-key".into();
    configure_profile(&mut cfg, true, true)?;
    assert!(cfg.accounts.iter().any(|a| a.name == "Existing cloud" && a.api.openai_api_key == "test-key"));
    assert!(cfg.api().is_local_ollama());
    assert!(cfg.api().openai_api_key.is_empty());
    assert!(cfg.voice.always_listening && cfg.voice.addressed_commands_only);
    assert!(cfg.confirm_dialog_enabled && cfg.human_override_enabled && !cfg.pointer_independent_mode);
    assert_eq!(cfg.voice.whisper_language, WhisperLanguage::Punjabi);
    let count = cfg.accounts.len();
    configure_profile(&mut cfg, true, true)?;
    assert_eq!(cfg.accounts.len(), count);
    Ok(())
}
