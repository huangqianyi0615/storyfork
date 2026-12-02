# StoryFork Roadmap

## v0.1 — Core Proof of Concept (Done)
- Local TXT auto-chapter parsing
- Immersive reader + "⚡ 穿书介入" parallel world branching
- OpenAI-compatible BYOK streaming + offline demo mode

## v0.2 — Open-Source Engineering & Editorial UI (Done)
- Feature-first modular architecture (`core/` + `features/`) with `AppController`
- Luxury hardcover bookshelf grid, 3 paper reading themes (宣纸白 / 复古羊皮 / 墨玉黑), tap-to-hide chrome
- Cinema-style fate choice cards (⚔️ 硬刚 / 🧭 智取 / 🎭 变数)
- One-tap API connection test + updated `gemini-3.8-flash` preset
- MIT License + GitHub Actions CI

## v0.3 — Power Reader Features (Done)
- GBK / UTF-8 / UTF-16 encoding auto-detection for legacy Chinese TXT files (`TextDecoder`)
- Pure-Dart EPUB 2 & EPUB 3 import with metadata, NCX/Nav TOC titles & spine ordering (`EpubParser`)
- Character & World State Live HUD (auto-extracted protagonist status / location / assets / affinity deltas)
- Parallel world story export to Markdown (`.md`) & plain text (`.txt`) with clipboard copy & file save (`StoryExporter`)

## v0.4 — Multiverse Visualization & Sharing (Next)
- Interactive branch tree visualizer (switch & compare parallel timelines at a glance)
- Shareable Story Card image export for social media (Xiaohongshu / Douyin / Bilibili)
- Public GitHub repository polish (screenshots, demo GIFs, issue templates)

## v1.0 — Public Release & Distribution
- App Store / Google Play / macOS DMG / Windows EXE release pipeline
- Bilingual (ZH / EN) localization & shareable Story Card packs

### Zero-Fee Release & Acquisition Milestones (Owner Priorities)
- **Android Direct Release APK**: Reproducible `flutter build apk --release --split-per-abi` script + checksum manifest so users can download and sideload directly without store fees.
- **iOS Zero-Fee Dual Track**:
  - Track A (Owner self-test): Xcode 7-day free personal Apple ID sideload checklist.
  - Track B (Public iOS users before \$99 Apple Developer): `flutter build web --release` PWA bundle with iOS "Add to Home Screen" manifest & safe-area polish, deployable to GitHub Pages or Cloudflare Pages.
- **Original Interactive Novel Content Funnel**: Built-in curated starter pack of high-hook original branching novels (multi-ending cliffhangers + shareable Story Cards) to drive Xiaohongshu / social acquisition before paying for App Store distribution.
