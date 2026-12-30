<div align="center">

<img src="assets/budive-banner.png" alt="BUDIVE — Your voice. Your AI. Your computer. Built in Rust." width="100%" />

# BUDIVE

**Your voice. Your AI. Your computer.**

A fast, open-source desktop AI agent built in Rust. Talk to your PC, give it a task, and watch it work through its real interface.

[![Rust](https://img.shields.io/badge/Built%20with-Rust-F74C00?style=flat-square&logo=rust&logoColor=white)](https://www.rust-lang.org/)
[![Source version](https://img.shields.io/badge/Source-v5.0.2-7567F8?style=flat-square)](Cargo.toml)
[![License](https://img.shields.io/badge/License-MIT-blueviolet?style=flat-square)](LICENSE)
[![Latest release](https://img.shields.io/github/v/release/kanwarjotsahota01-a11y/BUDIVE?style=flat-square&label=Latest%20release)](https://github.com/kanwarjotsahota01-a11y/BUDIVE/releases)
[![Windows](https://img.shields.io/badge/Windows-x64-0078D4?style=flat-square&logo=windows&logoColor=white)](#install-on-windows-x64)
[![macOS](https://img.shields.io/badge/macOS-Apple%20Silicon-111111?style=flat-square&logo=apple&logoColor=white)](#install-on-macos)
[![Linux](https://img.shields.io/badge/Linux-Supported%20from%20source-FCC624?style=flat-square&logo=linux&logoColor=black)](#install-on-linux)

**[Download BUDIVE](https://github.com/kanwarjotsahota01-a11y/BUDIVE/releases)** · **[Quick setup](#recommended-full-pc-setup)** · **[Punjabi voice](#punjabi-voice-control)** · **[Local AI](#free-local-ai)** · **[Build from source](#developer-quick-start)**

</div>

---

## Meet BUDIVE

BUDIVE combines voice recognition, screen understanding and native computer automation in one lightweight desktop application. Speak or type what you want to do, adjust the task while it runs, and stop it whenever you need to take over.

Its Rust engine handles routine desktop operations locally, while a model helps plan more complex tasks. Choose your own AI provider or run a compatible local model on your PC.

**No separate BUDIVE subscription is required.** Hosted AI accounts, API charges and usage limits still apply. Local AI has no hosted API quota and is limited by your hardware instead.

> **Project status:** The current source declares version **5.0.2**. Release artifacts may lag behind the source; check GitHub Releases for the actual downloadable version. The roadmap is not a list of completed features.

## What BUDIVE can do

| Feature | Capability |
| :--- | :--- |
| 🎙️ Voice control | Speak naturally, use text commands, and steer an active task with partial speech transcripts. |
| 🌐 Multilingual speech | Local speech recognition options include Punjabi, Urdu, Hindi, English and other supported languages. |
| 🖱️ Computer control | Use accessibility actions and native mouse, keyboard, scrolling, dragging and clicking where supported. |
| 👁️ Screen understanding | Inspect visible interface controls and screenshots to help plan and verify tasks. |
| ⚡ Rust-powered execution | Native command routing, compact UI information, visual change detection and warm model sessions. |
| 🧠 Local or hosted models | Connect to Ollama or compatible endpoints, supported CLI accounts or direct AI APIs. |
| 🪟 Desktop companion | Dynamic Notch, task status, agent cursor overlay, tray controls and conversation timeline. |
| 🔄 Task steering | Change your instructions while the agent works, interrupt a task and resume appropriately. |
| 🛑 User control | Stop a run using the Escape key or the on-screen Stop control; review sensitive actions. |

## Quick start

### Install on Windows x64

Choose the package that matches your needs. Check the **Assets** section of the release you download.

| Package | Best for |
| :--- | :--- |
| **BUDIVE-Full-PC-Setup.exe** | Recommended: Windows app, local AI and the Punjabi speech setup when available for that release. |
| **BUDIVE-Setup.exe** | Standard installation with a choice of AI provider and optional voice models. |
| **BUDIVE-Portable-x64.zip** | Run from an extracted folder without installing the main application. |

**[Open GitHub Releases](https://github.com/kanwarjotsahota01-a11y/BUDIVE/releases)**

The Windows installers are currently unsigned. Verify the SHA-256 checksums from the same official release before running any installer; do not disable antivirus or Windows security.

### Recommended full PC setup

The v5.0.2 source includes a full-PC setup path designed for hands-free Windows use.

1. Exit any existing BUDIVE instance from the system tray.
2. Download and run **BUDIVE-Full-PC-Setup.exe**, if available in the release.
3. Review the installer's prompts and confirm the setup.
4. Allow it to install the app, official Ollama runtime, compatible local model and multilingual voice pack.
5. Open BUDIVE and check the selected microphone, local model and voice language.
6. Say **“BUDIVE, Calculator kholo”** or use the text interface.

Initial setup needs an internet connection and several gigabytes of free storage. Model downloads and transcription may take time, especially on a 4 GB VRAM GPU.

The setup configures a separate local model account so existing cloud accounts can be retained. Actual microphone recognition, visual understanding and mouse control must be tested on the user's own desktop.

### Standard or portable installation

- Standard: Run `BUDIVE-Setup.exe` and follow the welcome screen. The app installs per user and adds a Start menu entry.
- Portable: Extract the **entire** ZIP archive and launch `budive.exe`.
- Choose **Install voice** or continue with text only.
- Select a supported provider in Settings, or follow the local AI guide below.

A packaged Windows application does not require the Rust developer toolchain.

### Verify your download

In PowerShell, from the directory containing the installer and its release checksum manifest:

```powershell
Get-FileHash .\BUDIVE-Full-PC-Setup.exe -Algorithm SHA256
Get-Content .\SHA256SUMS-Windows.txt
```

Compare the hash with the entry for the exact installer you downloaded. For other packages, replace the filename in the first command. If the hashes do not match, do not run the file.

## Punjabi voice control

BUDIVE supports local multilingual Whisper speech recognition and common Punjabi command routes.

1. Open **Settings → Voice**.
2. Select **Whisper Small** and download the model if needed.
3. Set **Punjabi** as the language.
4. Check the selected microphone.
5. Use **Alt+Shift+Space** to toggle listening, or configure the hands-free setup.

| Say it in Punjabi | Roman Punjabi / English |
| :--- | :--- |
| ਬੁਡਾਈਵ, ਕੈਲਕੁਲੇਟਰ ਖੋਲ੍ਹੋ। | BUDIVE, Calculator kholo. |
| ਯੂਟਿਊਬ ਖੋਲ੍ਹੋ। | YouTube kholo. |
| ਰੁਕੋ। | Ruko. / Stop. |

Longer or unfamiliar instructions are handled by the configured AI model. Recognition accuracy depends on the microphone, speech model, background noise and language mixing.

The full-PC setup supports addressed final utterances so background speech does not automatically become a task. You can disable listening through the mic toggle at any time.

### Voice and keyboard controls

| Control | Action |
| :--- | :--- |
| **Alt + Shift + Space** | Default microphone toggle. |
| **Esc** | Stop the active run. |
| **Stop** in the Dynamic Notch | Cancel the current task. |
| **Tray icon** | Open or quit BUDIVE. |
| **Hold to talk** | Optional Windows microphone behavior in Settings → Controls. |

Shortcuts can be changed in **Settings → Controls**. During native input gestures, avoid competing input; stop the run before making changes yourself if needed.

## Free local AI

Use a local model without a paid API key or hosted usage quota.

### 1. Install the local runtime

Download Ollama for Windows from its [official website](https://ollama.com/download). After installation, open PowerShell:

```powershell
ollama pull qwen2.5vl:3b
ollama list
```

### 2. Connect BUDIVE

1. Open **Settings → Model**.
2. Choose the **OpenAI-compatible** provider and **Ollama (Local)** preset.
3. Select **Fast local vision (3B)** or enter the installed model identifier.
4. Choose **Test connection**.
5. Start with a simple desktop task.

The local loopback connection does not require a cloud API key or silently fall back to a paid provider.

### Suggested hardware profile

| Component | Target configuration |
| :--- | :--- |
| OS | Windows 11 x64 |
| CPU | Intel Core i5-11400H or a comparable processor |
| GPU | NVIDIA GTX 1650 Max-Q (4 GB VRAM) or a compatible alternative |
| Memory | 24 GB RAM in the reference laptop |
| Speech recognition | Whisper Small multilingual |
| Local vision | Qwen2.5-VL 3B as a starting point |

This is a reference configuration for the MSI GF63 Thin, not a minimum requirement or a performance guarantee. Local model speed and accuracy vary with context size, quantization and available memory. Use smaller models or CPU fallback when necessary.

## Bring your own AI

BUDIVE connects to supported existing AI accounts and compatible endpoints.

| Provider category | Options |
| :--- | :--- |
| Local | Ollama, compatible local OpenAI-style endpoints |
| Subscription / CLI | ChatGPT via Codex, Claude Code, Antigravity, OpenCode, Cursor, Grok, Kiro and Pi |
| Direct API | OpenAI, Anthropic, Gemini and compatible API services |

Open **Settings → Providers** to select or add a provider. Use the provider's own authorized sign-in or API key, then select an available model.

**BUDIVE is free and open-source.** Cloud service plans, model availability, API credits and rate limits are determined by each provider.

Codex users can optionally select Fast mode for eligible models. This can consume more credits; see the [Model Guide](MODELS.md) and [official Codex speed documentation](https://developers.openai.com/codex/speed/).

## How it works

```mermaid
flowchart LR
    A["Voice or text"] --> B["Command router"]
    C["Screen and UI context"] --> D["AI planner"]
    B -->|Routine task| E["Action validation"]
    B -->|Complex task| D
    D --> E
    E --> F["Native desktop actions"]
    F --> G["Verify screen state"]
    G -->|Continue if needed| D
    G --> H["Task result"]
    I["User stop control"] -.-> F
```

- **Listen:** Local speech recognition produces partial and final transcripts.
- **Understand:** The command router recognizes routine commands; selected models plan complex ones.
- **Inspect:** Accessibility data and relevant screenshots give the planner context.
- **Act:** Native Rust tools execute supported desktop actions.
- **Verify:** UI snapshots, semantic waits and pixel change detection help confirm results.

Simple recognized operations can use local routing, while some configurations require a short provider readiness check. Exact speed and task outcomes depend on the provider and the application being controlled.

## System checks and troubleshooting

For the full local Windows setup, close BUDIVE and run these commands from its installed or portable executable folder:

```powershell
.\budive.exe pc-check --mic --screen
```

For an authorized first-time full-PC configuration:

```powershell
.\budive.exe pc-setup --always-listen --mouse-control --launch
```

| Issue | What to check |
| :--- | :--- |
| Voice doesn't respond | Microphone permissions, selected device, downloaded speech model and microphone toggle. |
| Punjabi is inaccurate | Select Whisper Small and Punjabi; reduce background noise and try shorter phrases. |
| Local AI cannot connect | Confirm Ollama is running, use `ollama list`, and verify the selected model in BUDIVE. |
| Mouse action doesn't work | Check the active window, stop any existing task and try a simple Calculator request. Protected or elevated apps may restrict input. |
| Provider error or quota reached | Check the selected account, model availability and provider usage limits. |
| Installer is missing | Check GitHub Releases for a published asset; the source version and latest release may differ. |

On Windows, **Unfiltered microphone** in the voice settings may help if driver processing clips the start of your speech. It can also reduce echo protection, so use headphones when appropriate.

## Other platforms

### Install on macOS

macOS 14 or later on Apple Silicon is the documented target.

- Build `BUDIVE-macOS-arm64.dmg` from source, or check Releases for an available Mac package.
- Give BUDIVE its required Accessibility and Screen & System Audio Recording permissions.
- Allow microphone access if you use voice control.
- Reopen the app after permission changes and select a provider.

Unsigned or non-notarized distributions may show operating system security prompts. Verify the package's source and checksum before proceeding.

### Install on Linux

See the [Linux setup and compatibility guide](docs/linux.md) for required packages, X11 and Wayland permissions, compositor shortcuts and source installation.

```bash
cargo build --release --locked -p budive-app
./scripts/install-linux.sh
```

Capabilities can vary by platform and desktop environment.

## Developer quick start

The project is a native Rust workspace. On Windows, install the MSVC Rust toolchain and Windows SDK before building.

```powershell
git clone https://github.com/kanwarjotsahota01-a11y/BUDIVE.git
cd BUDIVE

# Build from source
cargo build --locked --release --workspace

# Run the app
.\target\release\budive.exe

# Run workspace tests
cargo test --locked --workspace

# Run the native test suite
.\target\release\budive.exe test-suite --mode native
```

Additional diagnostic commands:

```powershell
.\target\release\budive.exe uia-dump
.\target\release\budive.exe providers --discover
.\target\release\budive.exe test-stt
```

### Rust workspace

| Crate | Responsibility |
| :--- | :--- |
| [budive-core](crates/budive-core) | Shared types, configuration and structured trace history. |
| [budive-uia](crates/budive-uia) | Accessibility tree, window and browser controls, UI event watching. |
| [budive-cursor](crates/budive-cursor) | Cursor overlay, screenshots, native input and visual change detection. |
| [budive-providers](crates/budive-providers) | Model adapters, provider connections and response parsing. |
| [budive-voice](crates/budive-voice) | Local audio capture, voice detection, recognition and steering. |
| [budive-agent](crates/budive-agent) | Planning, task execution, verification and recovery. |
| [budive-app](crates/budive-app) | Desktop companion, Dynamic Notch, tray controls and CLI. |

### Build a Windows installer

```powershell
.\scripts\package.ps1
```

Packaging outputs are written to `target\release\`. The repository's [Windows release workflow](.github/workflows/windows-release.yml) tests and packages the standard installer, full-PC installer and portable ZIP, then verifies their checksums before publication.

Release publication is manually triggered. Pushing a README or code change does not automatically create a new installer or a GitHub Release.

## Performance and roadmap

BUDIVE prioritizes efficient local operations, warm model sessions, voice steering and compact screen context.

- [Model Guide and recorded benchmarks](MODELS.md)
- [Dive 5 development roadmap](DIVE5.md)
- [GitHub Actions](https://github.com/kanwarjotsahota01-a11y/BUDIVE/actions)
- [Report a bug or request a feature](https://github.com/kanwarjotsahota01-a11y/BUDIVE/issues)

Published benchmark measurements are historical development results, not guarantees on every device. Roadmap targets, including future local reflex models and latency improvements, should not be interpreted as shipped features.

## Privacy and responsible automation

BUDIVE can interact with the desktop, so stay in control of what it can see and do.

- Speech recognition can run locally.
- When using a hosted AI service, transcripts, relevant interface context and screenshots may be sent to the selected provider.
- Local models keep inference on the configured local endpoint.
- Keep local configuration and API keys private; do not upload them to GitHub.
- Review sensitive actions and never allow unattended transactions or destructive changes.
- Stop or pause the assistant before entering credentials or handling private information.
- The documented Windows build inspects active windows and captures the primary screen for requested tasks; it is not a continuous all-display recording system.

Use the microphone toggle to stop listening, and Escape or the on-screen Stop control to cancel tasks.

## License and credits

BUDIVE is an adapted build of [BUA Dive](https://github.com/AliSharjeell/BUADive), originally developed by Ali Sharjeel and distributed under the MIT License.

The original copyright and license notices are retained in [LICENSE](LICENSE). Dependencies and optional model packages have their own licensing terms.

BUDIVE project maintainer: **HXPPY** ([kanwarjotsahota01-a11y](https://github.com/kanwarjotsahota01-a11y)).

---

<div align="center">

**BUDIVE**

Built in Rust. Designed for a conversational desktop.

**[Download](https://github.com/kanwarjotsahota01-a11y/BUDIVE/releases)** · **[Source](https://github.com/kanwarjotsahota01-a11y/BUDIVE)** · **[Issues](https://github.com/kanwarjotsahota01-a11y/BUDIVE/issues)**

</div>
