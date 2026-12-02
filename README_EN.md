<div align="center">

# StoryFork ⚡

**Read any novel. Fork any chapter. Rewrite fate on your own terms.**

*An open-source, local-first, BYOK (Bring Your Own Key) interactive novel reader built with Flutter for iOS, macOS, and Android.*

**English** · [简体中文](./README.md) · [Contributing](./CONTRIBUTING.md) · [MIT License](./LICENSE)

[![Flutter](https://img.shields.io/badge/Flutter-iOS%20%7C%20macOS%20%7C%20Android-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Local-First](https://img.shields.io/badge/Architecture-Local--First-2E7D32)](#why-storyfork)
[![BYOK](https://img.shields.io/badge/AI-BYOK%20%2F%20OpenAI--Compatible-B84A27)](#byok-ai-engine)
[![License: MIT](https://img.shields.io/badge/License-MIT-F0C987.svg)](./LICENSE)

</div>

---

## What is StoryFork?

Ever read a chapter so frustrating that you wished you could step right into the scene, flip the table, and hijack the plot yourself?

**StoryFork** turns any local `TXT`, `EPUB`, or `Markdown` novel into a living interactive story. Read peacefully in an editorial-grade reader—and the moment a twist makes you want to intervene, tap **⚡ Fork Story**. StoryFork spawns a **non-destructive parallel timeline** seeded with the surrounding chapter context, streams the rewritten scene live via SSE, tracks live RPG character affinities and inventory, and lets you export your fanfic branch to Markdown in one tap.

- **100% Local-First**: No account, no cloud lock-in, no backend relay server. Books, reading progress, parallel branches, and API keys stay strictly on your device.
- **BYOK + Instant Demo Mode**: Connect DeepSeek, Gemini, OpenAI, local Ollama, or any OpenAI-compatible API directly—or leave the API key blank to try the built-in interactive sample right out of the box.

---

## Core Features

### 1. Universal Local Novel Import (`TXT` / `GBK` / `UTF-16` / `EPUB` / `MD`)
- **Smart Charset Auto-Detection**: Automatically decodes `UTF-8`, `UTF-8 BOM`, `UTF-16 LE/BE`, and legacy `GBK / GB2312` files with a crash-proof lossy fallback so classic web novels import cleanly with zero mojibake.
- **Pure-Dart EPUB 2 & EPUB 3 Parser**: Extracts book metadata, TOC titles (NCX & EPUB3 nav), spine order, and clean paragraph formatting without heavy native dependencies.
- **Automatic Chapter Splitting**: Parses chapter headers into a structured table of contents and injects bounded prior-chapter context whenever you fork a scene.

### 2. Editorial Reading Experience & 3 Curated Paper Themes
- **Hardcover Bookshelf**: Tactile hardcover sleeves with gilded accents, reading progress bars, and parallel branch counters.
- **3 Eye-Friendly Paper Palettes**:
  - **Rice Paper (`#F8F4EC`)** — crisp daylight reading
  - **Parchment (`#F0E6CF`)** — warm vintage book tone
  - **Ink Night (`#101215`)** — low-glare dark mode
- **Distraction-Free Fullscreen**: Tap anywhere to toggle frosted-glass reading bars, adjust font size on the fly, and jump chapters smoothly.

### 3. Non-Destructive Parallel-World Story Forking (SSE Streaming)
- **Zero Damage to Canon**: Every intervention opens a dedicated `ForkBranch` anchored to the exact chapter—the original book is never modified.
- **Live SSE Streaming**: Watch your rewritten timeline unfold token-by-token with clean separation between narrative prose, structured state updates, and next-turn choices.
- **3 Fate Archetypes + Free-Form Input**: Pick a **Bold**, **Cunning**, or **Wildcard** fate card—or type any outrageous custom action. Undo the last turn whenever you want to explore another path.

### 4. Live RPG Status & Affinity HUD
- **Collapsible Real-Time HUD**: Tracks your protagonist's current condition, scene location, acquired assets/leverage, and each character's attitude with signed affinity deltas (e.g. `+15` / `-20`).
- **Turn-by-Turn Continuity**: Structured state snapshots are saved with each turn so your story branch stays coherent across long runs.

### 5. One-Tap Markdown & Plain Text Export
- **Share or Archive Anywhere**: Copy Markdown straight to your clipboard in one tap, or open the export sheet with live preview to save `.md` or `.txt` files.
- **Customizable Export Dossier**: Toggle whether to bundle the original anchor excerpt, the full original chapter, the latest RPG status dossier, or the full per-turn state log—ideal for Obsidian, Notion, or sharing fanfic threads.

---

## Why StoryFork?

Most interactive fiction apps trap readers behind proprietary catalogs, gem paywalls, and cloud-only saves. StoryFork puts the library, the model, and the stories back in your hands:

| Dimension | StoryFork (Open-Source) | Typical Pay-Per-Choice Apps |
| :--- | :--- | :--- |
| **Pricing Model** | **Free & MIT open-source** — pay only your own LLM provider (or **$0** with local Ollama / Demo Mode) | Diamonds, tickets, energy timers, and recurring subscriptions |
| **Book Library** | **Bring any novel you own** (`TXT`, `GBK`, `UTF-16`, `EPUB`, `MD`) | Locked to a closed, platform-curated catalog |
| **AI Model Freedom** | **BYOK** — DeepSeek, Gemini, OpenAI, Ollama, or any OpenAI-compatible endpoint | Opaque black-box model with hard context/length limits |
| **Privacy & Data** | **100% local-first** — keys and branches never pass through a middleman server | Account-bound cloud storage & usage tracking |
| **Canon Safety** | **Non-destructive parallel branches** per chapter with turn undo | Fixed scripted trees or destructive chat logs |
| **Story Portability** | **One-tap `.md` / `.txt` export** (with RPG status & original context) | Locked inside the app with no structured export |

---

## BYOK AI Engine

StoryFork speaks the standard OpenAI `/chat/completions` streaming protocol (SSE) with built-in one-tap presets:

- **DeepSeek** (`https://api.deepseek.com/v1`)
- **Google Gemini** (`https://generativelanguage.googleapis.com/v1beta/openai`)
- **OpenAI** (`https://api.openai.com/v1`)
- **Local Ollama** (`http://127.0.0.1:11434/v1`) — 100% offline interactive storytelling
- **Any OpenAI-compatible gateway** (OpenRouter, Groq, vLLM, LM Studio, etc.)

Includes a built-in **Test Connection** button and customizable **Reader Persona** prompt.

---

## Architecture

StoryFork keeps its Flutter codebase deliberately lean, modular, and easy to read:

```text
lib/
├── core/
│   ├── l10n/app_strings.dart        # Pure-Dart, zero-dependency ZH/EN string catalog
│   ├── state/app_controller.dart    # Unified ChangeNotifier state controller
│   └── theme/storyfork_theme.dart   # 3 editorial paper themes & hardcover palettes
├── models/
│   └── story_models.dart            # Novel, Chapter, ForkBranch, ForkTurn, StoryState, ApiConfig
├── services/
│   ├── ai_story_service.dart        # OpenAI-compatible SSE streaming + demo engine
│   ├── chapter_parser.dart          # Chapter detection & bounded context builder
│   ├── epub_parser.dart             # Pure-Dart EPUB 2/3 parser (archive + xml)
│   ├── text_decoder.dart            # UTF-8 / UTF-16 / GBK smart charset decoder
│   ├── story_exporter.dart          # Markdown & Plain Text branch exporter
│   └── storage_service.dart         # Local SharedPreferences persistence
└── features/
    ├── bookshelf/                   # Responsive hardcover bookshelf & file importer
    ├── reader/                      # Fullscreen tap-to-hide immersive reader
    ├── story_fork/                  # Parallel-world stream view, RPG HUD & export sheet
    └── settings/                    # BYOK presets, persona & live connection tester
```

---

## Quick Start

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart SDK `^3.14.0` as configured in `pubspec.yaml`)
- Xcode (for iOS / macOS) or Android Studio (for Android)

### Run Locally

```bash
# 1. Clone the repository
git clone https://github.com/your-org/storyfork.git
cd storyfork

# 2. Fetch dependencies
flutter pub get

# 3. Run static analysis and tests
flutter analyze --no-fatal-infos
flutter test

# 4. Launch on your target platform
flutter run -d macos      # macOS desktop
flutter run -d ios        # iOS simulator / device
flutter run -d android    # Android emulator / device
```

> **Try immediately without an API key:** Launch the app, open the bundled sample novel, tap **⚡ Fork Story**, and start making choices in built-in Demo Mode. Add your own API key anytime from the top-right model pill.

---

## Contributing

Contributions are warmly welcome! Please read [CONTRIBUTING.md](./CONTRIBUTING.md) before opening a pull request—it covers our branching rules, strict permissive-license dependency policy (`MIT / BSD / Apache-2.0` only), bilingual copy conventions, and required CI checks.

---

## License

Released under the [MIT License](./LICENSE).  
Copyright © 2026 StoryFork Contributors.
