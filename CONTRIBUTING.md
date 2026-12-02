# Contributing to StoryFork

Thank you for your interest in contributing to **StoryFork**!  
StoryFork is built to stay **local-first, clean, readable, and strictly permissively licensed**. Please review the guidelines below before opening a pull request.

*(Scroll down for the [简体中文贡献简版](#简体中文贡献指南简版).)*

---

## 1. Branching & Git Workflow

- **Never commit or force-push directly to `main`.**
- Always create a dedicated branch off `main` using a clear prefix:
  - `feat/<short-topic>` — new user-facing capabilities
  - `fix/<short-topic>` — bug fixes
  - `docs/<short-topic>` — documentation & localization improvements
  - `chore/<short-topic>` — tooling, refactoring, or tests
- Keep pull requests focused and minimal in scope. Before large refactors or adding new screens, summarize your plan and affected files in your PR description.

```bash
git checkout main
git pull origin main
git checkout -b feat/your-feature-name
```

---

## 2. Dependency & Open-Source License Policy (Hard Red Line)

StoryFork is released under the **MIT License**. To keep the project safe for commercial and open-source distribution:

- **Allowed licenses ONLY**: `MIT`, `BSD-2-Clause`, `BSD-3-Clause`, `Apache-2.0`, `ISC`, or `Zlib`.
- **Strictly forbidden**: `GPL`, `AGPL`, `LGPL`, `SSPL`, or proprietary/unclear licenses.
- **Prefer pure Dart & minimal dependencies**: Avoid adding a new package if the task can be solved cleanly in a small amount of readable Dart code.
- Whenever you add or upgrade a dependency in `pubspec.yaml`, note its exact license in your PR description.

---

## 3. Code Quality & PR Verification Gate

Every pull request **must** pass both static analysis and the full test suite locally before requesting review:

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

### Non-Negotiable Rules
1. **Zero analyzer errors or warnings** from `flutter analyze --no-fatal-infos`.
2. **100% passing tests** from `flutter test`.
3. **Never weaken or delete existing tests**, and never write placeholder/trivial assertions just to turn CI green.
4. **Keep architecture clean and approachable**: Prefer straightforward, well-typed Dart modules without over-engineered abstractions.
5. **Bilingual copy parity**: When adding new UI strings to `lib/core/l10n/app_strings.dart`, always populate both `AppStrings.zh` and `AppStrings.en` and keep `test/app_strings_test.dart` green.

---

## 4. Commit Message Style

Use concise, imperative commit messages (Conventional Commits recommended):

- `feat(reader): add keyboard shortcuts for desktop chapter navigation`
- `fix(epub): handle relative OPF spine paths on Windows archives`
- `docs(i18n): add English README and contributing guidelines`
- `test(l10n): verify zh/en parity in AppStrings`

---

## 简体中文贡献指南（简版）

欢迎为 **StoryFork** 贡献代码、文档与双语文案！提交 PR 前请务必遵守以下 3 条红线：

1. **分支规范**：严禁直接向 `main` 分支提交或强推（force-push）。所有改动请基于 `main` 新建独立分支（如 `feat/xxx`、`fix/xxx`、`docs/xxx`）开发后发起 PR。
2. **开源依赖合规红线**：新增任何第三方包必须为 **MIT / BSD / Apache-2.0**（或同类宽松协议），**严禁引入 GPL / AGPL / LGPL 或协议不明的依赖**；优先使用纯 Dart 简洁实现。
3. **PR 质量门禁（不绿不合）**：提交前必须在本地运行并全部通过：
   ```bash
   flutter pub get
   flutter analyze --no-fatal-infos
   flutter test
   ```
   严禁为了过检查而删减现有测试或写假断言；如在 `lib/core/l10n/app_strings.dart` 新增文案，需同时补齐 `zh` 与 `en` 字段并确保 `test/app_strings_test.dart` 通过。
