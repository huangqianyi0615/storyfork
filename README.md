# StoryFork ⚡

> **读到不爽，随时穿书改剧情。**
> An open-source, local-first, BYOK interactive novel reader built with Flutter.

## Why StoryFork?
- **零逼氪 · 纯本地**：无后端服务器、无钻石内购，所有书籍与平行世界存档保存在本地。
- **任意 TXT 一键穿书**：导入本地小说，读到任意憋屈章节点击「⚡ 穿书介入」，在不破坏原著的前提下开启平行世界分支。
- **BYOK 自由模型**：支持任意 OpenAI 兼容接口（DeepSeek / Gemini / OpenAI / 本地 Ollama），自带免 Key 演示模式开箱即玩。
- **书卷级高定阅读体验**：实体精装书架、宣纸/羊皮/墨玉三套护眼纸张、全屏沉浸阅读与命运抉择卡片。

## Architecture
```text
lib/
├── core/
│   ├── state/app_controller.dart     # Unified ChangeNotifier state controller
│   └── theme/storyfork_theme.dart    # Editorial paper palettes & hardcover tokens
├── models/story_models.dart          # Domain entities (Novel, Chapter, ForkBranch, ApiConfig)
├── services/                         # ChapterParser, AiStoryService (SSE), StorageService
└── features/
    ├── bookshelf/                    # Hardcover grid bookshelf
    ├── reader/                       # Fullscreen tap-to-hide immersive reader
    ├── story_fork/                   # Parallel-world interactive narrative & fate cards
    └── settings/                     # BYOK presets & live connection tester
```

## Quick Start
```bash
flutter pub get
flutter test
flutter run -d macos        # or: flutter run -d "iPhone 17 Pro"
```

## License
MIT © 2026 StoryFork Contributors
