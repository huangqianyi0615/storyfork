/// Pure-Dart, zero-dependency bilingual UI strings for StoryFork.
///
/// Keeps all user-facing copy strongly typed, immutable, and testable without
/// depending on Flutter widgets or external localization code generators.
enum AppLocale {
  zh(languageCode: 'zh', displayName: '简体中文'),
  en(languageCode: 'en', displayName: 'English');

  final String languageCode;
  final String displayName;

  const AppLocale({
    required this.languageCode,
    required this.displayName,
  });

  /// Resolves a locale code such as `'en'`, `'en-US'`, `'zh'`, or `'zh_CN'`.
  /// Defaults to [AppLocale.zh] when unrecognized or empty.
  static AppLocale fromCode(String? code) {
    if (code == null) return AppLocale.zh;
    final normalized = code.trim().toLowerCase();
    if (normalized == 'en' ||
        normalized.startsWith('en-') ||
        normalized.startsWith('en_')) {
      return AppLocale.en;
    }
    return AppLocale.zh;
  }
}

/// Strongly typed, immutable catalog of core UI copy for StoryFork.
class AppStrings {
  final AppLocale locale;

  // Brand & Paper Themes
  final String appName;
  final String appTagline;
  final String paperThemeRicePaper;
  final String paperThemeParchment;
  final String paperThemeInkNight;
  final String languageLabel;

  // Bookshelf
  final String bookshelfTitle;
  final String importNovelButton;
  final String importDialogTitle;
  final String configureModelButton;
  final String sampleBadge;
  final String localCollectionBadge;
  final String defaultImportedNovelTitle;
  final String defaultImportedNovelAuthor;
  final String deleteNovelTooltip;
  final String importFailedPrefix;

  // Reader
  final String tableOfContentsTooltip;
  final String parallelSavesTooltip;
  final String emptyBranchesHint;
  final String previousChapter;
  final String nextChapter;
  final String decreaseFontTooltip;
  final String increaseFontTooltip;
  final String forkStoryCta;
  final String parallelWorldSuffix;

  // Story Fork & Fate Decisions
  final String demoModeBadge;
  final String originalAnchorTitle;
  final String forkPointReadyTitle;
  final String forkPointReadyDescription;
  final String streamingPlaceholder;
  final String inputHintStreaming;
  final String inputHintIdle;
  final String archetypeConfront;
  final String archetypeScheme;
  final String archetypeWildcard;
  final String starterChoiceConfront;
  final String starterChoiceScheme;
  final String starterChoiceWildcard;
  final String emptyModelResponseError;

  // Timeline Rewind
  final String undoTurnTooltip;
  final String timelineTitle;
  final String timelineEmptyHint;
  final String rewindToTurnAction;
  final String rewindConfirmTitle;
  final String rewindConfirmBody;
  final String cancelAction;
  final String confirmAction;

  // RPG Status HUD
  final String hudLiveStatusBadge;
  final String hudProtagonistLabel;
  final String hudLocationLabel;
  final String hudAssetsLabel;
  final String hudCharactersLabel;
  final String hudExpandTooltip;
  final String hudCollapseTooltip;

  // Export Sheet
  final String exportSheetTitle;
  final String exportQuickCopyButton;
  final String exportFileButton;
  final String exportTooltip;
  final String exportFormatMarkdownLabel;
  final String exportFormatMarkdownDesc;
  final String exportFormatPlainTextLabel;
  final String exportFormatPlainTextDesc;
  final String exportIncludeExcerpt;
  final String exportIncludeOriginalChapter;
  final String exportIncludeStoryState;
  final String exportIncludeTurnStates;
  final String exportCopyAllButton;
  final String exportDialogTitle;
  final String exportFailedPrefix;

  // API Settings (BYOK)
  final String apiSettingsTitle;
  final String apiSettingsSubtitle;
  final String apiBaseUrlLabel;
  final String apiKeyLabel;
  final String apiKeyHint;
  final String apiModelLabel;
  final String apiPersonaLabel;
  final String apiPresetOllama;
  final String apiTestConnectionButton;
  final String apiSaveButton;
  final String apiConfigSavedToast;

  const AppStrings({
    required this.locale,
    required this.appName,
    required this.appTagline,
    required this.paperThemeRicePaper,
    required this.paperThemeParchment,
    required this.paperThemeInkNight,
    required this.languageLabel,
    required this.bookshelfTitle,
    required this.importNovelButton,
    required this.importDialogTitle,
    required this.configureModelButton,
    required this.sampleBadge,
    required this.localCollectionBadge,
    required this.defaultImportedNovelTitle,
    required this.defaultImportedNovelAuthor,
    required this.deleteNovelTooltip,
    required this.importFailedPrefix,
    required this.tableOfContentsTooltip,
    required this.parallelSavesTooltip,
    required this.emptyBranchesHint,
    required this.previousChapter,
    required this.nextChapter,
    required this.decreaseFontTooltip,
    required this.increaseFontTooltip,
    required this.forkStoryCta,
    required this.parallelWorldSuffix,
    required this.demoModeBadge,
    required this.originalAnchorTitle,
    required this.forkPointReadyTitle,
    required this.forkPointReadyDescription,
    required this.streamingPlaceholder,
    required this.inputHintStreaming,
    required this.inputHintIdle,
    required this.archetypeConfront,
    required this.archetypeScheme,
    required this.archetypeWildcard,
    required this.starterChoiceConfront,
    required this.starterChoiceScheme,
    required this.starterChoiceWildcard,
    required this.emptyModelResponseError,
    required this.undoTurnTooltip,
    required this.timelineTitle,
    required this.timelineEmptyHint,
    required this.rewindToTurnAction,
    required this.rewindConfirmTitle,
    required this.rewindConfirmBody,
    required this.cancelAction,
    required this.confirmAction,
    required this.hudLiveStatusBadge,
    required this.hudProtagonistLabel,
    required this.hudLocationLabel,
    required this.hudAssetsLabel,
    required this.hudCharactersLabel,
    required this.hudExpandTooltip,
    required this.hudCollapseTooltip,
    required this.exportSheetTitle,
    required this.exportQuickCopyButton,
    required this.exportFileButton,
    required this.exportTooltip,
    required this.exportFormatMarkdownLabel,
    required this.exportFormatMarkdownDesc,
    required this.exportFormatPlainTextLabel,
    required this.exportFormatPlainTextDesc,
    required this.exportIncludeExcerpt,
    required this.exportIncludeOriginalChapter,
    required this.exportIncludeStoryState,
    required this.exportIncludeTurnStates,
    required this.exportCopyAllButton,
    required this.exportDialogTitle,
    required this.exportFailedPrefix,
    required this.apiSettingsTitle,
    required this.apiSettingsSubtitle,
    required this.apiBaseUrlLabel,
    required this.apiKeyLabel,
    required this.apiKeyHint,
    required this.apiModelLabel,
    required this.apiPersonaLabel,
    required this.apiPresetOllama,
    required this.apiTestConnectionButton,
    required this.apiSaveButton,
    required this.apiConfigSavedToast,
  });

  /// Returns the strongly typed string table for [locale].
  static AppStrings of(AppLocale locale) {
    return switch (locale) {
      AppLocale.zh => zh,
      AppLocale.en => en,
    };
  }

  /// Simplified Chinese string catalog.
  static const AppStrings zh = AppStrings(
    locale: AppLocale.zh,
    // Brand & Paper Themes
    appName: 'StoryFork',
    appTagline: '开源穿书阅读器 · 读到不爽，亲手改写命运',
    paperThemeRicePaper: '宣纸白',
    paperThemeParchment: '羊皮卷',
    paperThemeInkNight: '墨玉黑',
    languageLabel: '界面语言',
    // Bookshelf
    bookshelfTitle: '我的藏书',
    importNovelButton: '导入 TXT / EPUB',
    importDialogTitle: '导入本地 TXT / EPUB / Markdown 小说',
    configureModelButton: '配置模型',
    sampleBadge: '内置互动范本',
    localCollectionBadge: '本地典藏',
    defaultImportedNovelTitle: '本地导入小说',
    defaultImportedNovelAuthor: '本地典藏',
    deleteNovelTooltip: '移除书籍',
    importFailedPrefix: '导入失败',
    // Reader
    tableOfContentsTooltip: '目录',
    parallelSavesTooltip: '平行世界存档',
    emptyBranchesHint: '本书还没有平行世界分支。点击「⚡ 穿书介入」即可在不破坏原著的前提下改写剧情！',
    previousChapter: '上一章',
    nextChapter: '下一章',
    decreaseFontTooltip: '缩小字号',
    increaseFontTooltip: '放大字号',
    forkStoryCta: '穿书介入',
    parallelWorldSuffix: '平行世界',
    // Story Fork & Fate Decisions
    demoModeBadge: '演示模式',
    originalAnchorTitle: '原著切入锚点（已自动注入前文上下文）',
    forkPointReadyTitle: '命运分叉点已开启',
    forkPointReadyDescription:
        '你正站在原著的转折瞬间。点选下方任意一张命运卡，或直接输入你想干的离谱操作——所有改写只存在这条平行世界里，绝不破坏原著。',
    streamingPlaceholder: '世界线正在重构推演…',
    inputHintStreaming: '平行世界推演中…',
    inputHintIdle: '或输入你的自由行动，亲手改写命运…',
    archetypeConfront: '硬刚',
    archetypeScheme: '智取',
    archetypeWildcard: '变数',
    starterChoiceConfront: '直接掀桌子硬刚，拒绝原著里的憋屈剧情',
    starterChoiceScheme: '不动声色套话，先摸清对方藏在暗处的底牌',
    starterChoiceWildcard: '反手抢走原著主角的机缘，让剧情彻底失控',
    emptyModelResponseError: '模型未返回有效内容，请点击右上角「测试连接」检查接口。',
    // Timeline Rewind
    undoTurnTooltip: '撤回上一幕',
    timelineTitle: '时间线回溯',
    timelineEmptyHint: '当前分支还没有可回溯的推演节点。',
    rewindToTurnAction: '回溯至此幕',
    rewindConfirmTitle: '确认回溯时间线？',
    rewindConfirmBody: '回溯后，该节点之后的平行剧情将被移除，原著章节不受影响。',
    cancelAction: '取消',
    confirmAction: '确认',
    // RPG Status HUD
    hudLiveStatusBadge: '⚡ 实时局势',
    hudProtagonistLabel: '主角状态',
    hudLocationLabel: '当前位置',
    hudAssetsLabel: '持有物与筹码',
    hudCharactersLabel: '人物关系与好感',
    hudExpandTooltip: '展开实时局势',
    hudCollapseTooltip: '收起实时局势',
    // Export Sheet
    exportSheetTitle: '导出平行世界',
    exportQuickCopyButton: '一键复制 Markdown',
    exportFileButton: '导出文件',
    exportTooltip: '导出平行世界 (MD/TXT)',
    exportFormatMarkdownLabel: 'Markdown',
    exportFormatMarkdownDesc: '适合图文分享，或导入 Obsidian / Notion 整理二创',
    exportFormatPlainTextLabel: '纯文本 TXT',
    exportFormatPlainTextDesc: '无标记纯净排版，适合直接阅读或导入回任意阅读器',
    exportIncludeExcerpt: '附带原著切入锚点',
    exportIncludeOriginalChapter: '附带原章节全文',
    exportIncludeStoryState: '附带 RPG 局势档案',
    exportIncludeTurnStates: '附带每幕状态演进',
    exportCopyAllButton: '复制全文',
    exportDialogTitle: '导出平行世界故事',
    exportFailedPrefix: '保存文件失败',
    // API Settings (BYOK)
    apiSettingsTitle: '模型引擎配置 (BYOK)',
    apiSettingsSubtitle: '密钥仅保存在本机，直连模型无中间商；留空 Key 自动开启免配置演示模式。',
    apiBaseUrlLabel: 'Base URL',
    apiKeyLabel: 'API Key',
    apiKeyHint: 'sk-... 或 AIza...',
    apiModelLabel: '模型名称 (Model)',
    apiPersonaLabel: '穿书人设（AI 将围绕此人设推演剧情）',
    apiPresetOllama: '本地 Ollama',
    apiTestConnectionButton: '测试连接',
    apiSaveButton: '保存并启用',
    apiConfigSavedToast: '模型配置已保存在本机',
  );

  /// English string catalog.
  static const AppStrings en = AppStrings(
    locale: AppLocale.en,
    // Brand & Paper Themes
    appName: 'StoryFork',
    appTagline: 'Open-source interactive reader · Fork any chapter and rewrite fate',
    paperThemeRicePaper: 'Rice Paper',
    paperThemeParchment: 'Parchment',
    paperThemeInkNight: 'Ink Night',
    languageLabel: 'Language',
    // Bookshelf
    bookshelfTitle: 'My Library',
    importNovelButton: 'Import TXT / EPUB',
    importDialogTitle: 'Import local TXT, EPUB, or Markdown novel',
    configureModelButton: 'Set Up AI',
    sampleBadge: 'Interactive Sample',
    localCollectionBadge: 'Local Edition',
    defaultImportedNovelTitle: 'Imported Novel',
    defaultImportedNovelAuthor: 'Local Collection',
    deleteNovelTooltip: 'Remove book',
    importFailedPrefix: 'Import failed',
    // Reader
    tableOfContentsTooltip: 'Table of Contents',
    parallelSavesTooltip: 'Parallel Branches',
    emptyBranchesHint:
        'No parallel branches yet. Tap "⚡ Fork Story" to rewrite the plot without altering the original book.',
    previousChapter: 'Previous',
    nextChapter: 'Next',
    decreaseFontTooltip: 'Decrease font size',
    increaseFontTooltip: 'Increase font size',
    forkStoryCta: 'Fork Story',
    parallelWorldSuffix: 'Parallel World',
    // Story Fork & Fate Decisions
    demoModeBadge: 'Demo Mode',
    originalAnchorTitle: 'Original Anchor (Prior context injected)',
    forkPointReadyTitle: 'Fork Point Opened',
    forkPointReadyDescription:
        'You stand at a turning point in the original novel. Pick a fate card below or type your own bold move—every twist lives in this parallel branch without touching the source text.',
    streamingPlaceholder: 'Reshaping the timeline…',
    inputHintStreaming: 'Generating parallel timeline…',
    inputHintIdle: 'Or type any free-form action to rewrite fate…',
    archetypeConfront: 'Bold',
    archetypeScheme: 'Cunning',
    archetypeWildcard: 'Wildcard',
    starterChoiceConfront: 'Flip the table and refuse the humiliating plot head-on',
    starterChoiceScheme: 'Play it cool and probe for their hidden leverage first',
    starterChoiceWildcard: 'Steal the canon protagonist’s big break and derail everything',
    emptyModelResponseError:
        'The model returned an empty response. Open AI settings and run "Test Connection".',
    // Timeline Rewind
    undoTurnTooltip: 'Undo last turn',
    timelineTitle: 'Timeline Rewind',
    timelineEmptyHint: 'No turns available to rewind in this branch yet.',
    rewindToTurnAction: 'Rewind to this turn',
    rewindConfirmTitle: 'Rewind timeline here?',
    rewindConfirmBody:
        'Turns after this checkpoint will be removed from this branch. Your original novel stays untouched.',
    cancelAction: 'Cancel',
    confirmAction: 'Confirm',
    // RPG Status HUD
    hudLiveStatusBadge: '⚡ Live Status',
    hudProtagonistLabel: 'Protagonist',
    hudLocationLabel: 'Location',
    hudAssetsLabel: 'Assets & Leverage',
    hudCharactersLabel: 'Characters & Affinity',
    hudExpandTooltip: 'Expand status HUD',
    hudCollapseTooltip: 'Collapse status HUD',
    // Export Sheet
    exportSheetTitle: 'Export Parallel Story',
    exportQuickCopyButton: 'Copy Markdown',
    exportFileButton: 'Export File',
    exportTooltip: 'Export Branch (MD/TXT)',
    exportFormatMarkdownLabel: 'Markdown',
    exportFormatMarkdownDesc:
        'Structured headings & quotes ready for Obsidian, Notion, or sharing',
    exportFormatPlainTextLabel: 'Plain Text',
    exportFormatPlainTextDesc:
        'Clean markup-free layout ready for reading or re-importing into any reader',
    exportIncludeExcerpt: 'Include original anchor excerpt',
    exportIncludeOriginalChapter: 'Include full original chapter',
    exportIncludeStoryState: 'Include RPG status dossier',
    exportIncludeTurnStates: 'Include per-turn state log',
    exportCopyAllButton: 'Copy All',
    exportDialogTitle: 'Export Parallel Story',
    exportFailedPrefix: 'Failed to save file',
    // API Settings (BYOK)
    apiSettingsTitle: 'AI Engine Settings (BYOK)',
    apiSettingsSubtitle:
        'Your key stays strictly on-device with direct API calls. Leave API Key blank for instant Demo Mode.',
    apiBaseUrlLabel: 'Base URL',
    apiKeyLabel: 'API Key',
    apiKeyHint: 'sk-... or AIza...',
    apiModelLabel: 'Model Name',
    apiPersonaLabel: 'Reader Persona (guides AI narration)',
    apiPresetOllama: 'Local Ollama',
    apiTestConnectionButton: 'Test Connection',
    apiSaveButton: 'Save & Activate',
    apiConfigSavedToast: 'Model settings saved locally',
  );

  // ---------------------------------------------------------------------------
  // Parameterized formatting helpers
  // ---------------------------------------------------------------------------

  bool get _isZh => locale == AppLocale.zh;

  /// Formats a library book count, e.g. `"3 册"` or `"3 books"`.
  String booksCount(int n) =>
      _isZh ? '$n 册' : (n == 1 ? '1 book' : '$n books');

  /// Formats a total chapter count, e.g. `"共 12 章"` or `"12 chapters"`.
  String chaptersCount(int n) =>
      _isZh ? '共 $n 章' : (n == 1 ? '1 chapter' : '$n chapters');

  /// Formats full chapter reading progress, e.g. `"第 2 / 10 章"` or `"Chapter 2 of 10"`.
  String chapterProgress(int current, int total) =>
      _isZh ? '第 $current / $total 章' : 'Chapter $current of $total';

  /// Formats compact chapter progress for book cards, e.g. `"2/10章"` or `"2/10 ch"`.
  String chapterProgressCompact(int current, int total) =>
      _isZh ? '$current/$total章' : '$current/$total ch';

  /// Formats parallel branch count badge, e.g. `"⚡ 2 条平行世界"` or `"⚡ 2 branches"`.
  String branchesCount(int n) =>
      _isZh ? '⚡ $n 条平行世界' : (n == 1 ? '⚡ 1 branch' : '⚡ $n branches');

  /// Formats a turn count, e.g. `"4 幕"` or `"4 turns"`.
  String turnsCount(int n) =>
      _isZh ? '$n 幕' : (n == 1 ? '1 turn' : '$n turns');

  /// Formats branch subtitle in saved branches sheet.
  String branchTurnsSummary(int n) => _isZh
      ? '已推演 $n 幕平行剧情'
      : (n == 1 ? '1 parallel turn played' : '$n parallel turns played');

  /// Formats header pill in the story fork screen.
  String parallelDivergedHeader(int n) => _isZh
      ? '平行世界 · 偏离 $n 幕'
      : (n == 1 ? 'Parallel World · 1 turn diverged' : 'Parallel World · $n turns diverged');

  /// Formats the per-turn banner label, e.g. `"第 1 幕"` or `"Turn 1"`.
  String turnBannerLabel(int step) => _isZh ? '第 $step 幕' : 'Turn $step';

  /// Formats the paper theme toggle tooltip.
  String cycleThemeTooltip(String themeLabel) =>
      _isZh ? '切换纸张主题（当前：$themeLabel）' : 'Switch paper theme (Current: $themeLabel)';

  /// Formats the snackbar toast after importing a novel.
  String novelImportedToast(String title, String format, int chapters) => _isZh
      ? '已上架《$title》（$format），${chaptersCount(chapters)}'
      : 'Added "$title" ($format) · ${chaptersCount(chapters)}';

  /// Formats export sheet metadata badge, e.g. `"3 幕 · 1280 字"` or `"3 turns · 1280 chars"`.
  String exportMetaBadge(int turns, int chars) => _isZh
      ? '${turnsCount(turns)} · $chars 字'
      : '${turnsCount(turns)} · $chars chars';

  /// Formats quick Markdown copy confirmation toast.
  String copiedMarkdownToast(int turns, int chars) => _isZh
      ? '已一键复制 Markdown（${exportMetaBadge(turns, chars)}）'
      : 'Copied Markdown (${exportMetaBadge(turns, chars)})';

  /// Formats full export copy confirmation toast.
  String copiedExportToast(String formatLabel, int chars) => _isZh
      ? '已复制 $formatLabel 全文（共 $chars 字）到剪贴板'
      : 'Copied $formatLabel ($chars chars) to clipboard';

  /// Formats save file button label, e.g. `"保存为 .md"` or `"Save as .md"`.
  String saveAsExtensionButton(String extension) {
    final cleanExt = extension.startsWith('.') ? extension.substring(1) : extension;
    return _isZh ? '保存为 .$cleanExt' : 'Save as .$cleanExt';
  }

  /// Formats file saved confirmation toast.
  String exportedFileToast(String fileName) =>
      _isZh ? '已导出《$fileName》' : 'Exported "$fileName"';

  /// Formats signed affinity delta pill for RPG character status.
  String affinityDeltaLabel(int delta) => delta > 0 ? '+$delta' : '$delta';

  /// Exposes every named UI string field as an unmodifiable map for automated
  /// completeness and parity verification in tests.
  Map<String, String> toMap() => Map<String, String>.unmodifiable(<String, String>{
        'appName': appName,
        'appTagline': appTagline,
        'paperThemeRicePaper': paperThemeRicePaper,
        'paperThemeParchment': paperThemeParchment,
        'paperThemeInkNight': paperThemeInkNight,
        'languageLabel': languageLabel,
        'bookshelfTitle': bookshelfTitle,
        'importNovelButton': importNovelButton,
        'importDialogTitle': importDialogTitle,
        'configureModelButton': configureModelButton,
        'sampleBadge': sampleBadge,
        'localCollectionBadge': localCollectionBadge,
        'defaultImportedNovelTitle': defaultImportedNovelTitle,
        'defaultImportedNovelAuthor': defaultImportedNovelAuthor,
        'deleteNovelTooltip': deleteNovelTooltip,
        'importFailedPrefix': importFailedPrefix,
        'tableOfContentsTooltip': tableOfContentsTooltip,
        'parallelSavesTooltip': parallelSavesTooltip,
        'emptyBranchesHint': emptyBranchesHint,
        'previousChapter': previousChapter,
        'nextChapter': nextChapter,
        'decreaseFontTooltip': decreaseFontTooltip,
        'increaseFontTooltip': increaseFontTooltip,
        'forkStoryCta': forkStoryCta,
        'parallelWorldSuffix': parallelWorldSuffix,
        'demoModeBadge': demoModeBadge,
        'originalAnchorTitle': originalAnchorTitle,
        'forkPointReadyTitle': forkPointReadyTitle,
        'forkPointReadyDescription': forkPointReadyDescription,
        'streamingPlaceholder': streamingPlaceholder,
        'inputHintStreaming': inputHintStreaming,
        'inputHintIdle': inputHintIdle,
        'archetypeConfront': archetypeConfront,
        'archetypeScheme': archetypeScheme,
        'archetypeWildcard': archetypeWildcard,
        'starterChoiceConfront': starterChoiceConfront,
        'starterChoiceScheme': starterChoiceScheme,
        'starterChoiceWildcard': starterChoiceWildcard,
        'emptyModelResponseError': emptyModelResponseError,
        'undoTurnTooltip': undoTurnTooltip,
        'timelineTitle': timelineTitle,
        'timelineEmptyHint': timelineEmptyHint,
        'rewindToTurnAction': rewindToTurnAction,
        'rewindConfirmTitle': rewindConfirmTitle,
        'rewindConfirmBody': rewindConfirmBody,
        'cancelAction': cancelAction,
        'confirmAction': confirmAction,
        'hudLiveStatusBadge': hudLiveStatusBadge,
        'hudProtagonistLabel': hudProtagonistLabel,
        'hudLocationLabel': hudLocationLabel,
        'hudAssetsLabel': hudAssetsLabel,
        'hudCharactersLabel': hudCharactersLabel,
        'hudExpandTooltip': hudExpandTooltip,
        'hudCollapseTooltip': hudCollapseTooltip,
        'exportSheetTitle': exportSheetTitle,
        'exportQuickCopyButton': exportQuickCopyButton,
        'exportFileButton': exportFileButton,
        'exportTooltip': exportTooltip,
        'exportFormatMarkdownLabel': exportFormatMarkdownLabel,
        'exportFormatMarkdownDesc': exportFormatMarkdownDesc,
        'exportFormatPlainTextLabel': exportFormatPlainTextLabel,
        'exportFormatPlainTextDesc': exportFormatPlainTextDesc,
        'exportIncludeExcerpt': exportIncludeExcerpt,
        'exportIncludeOriginalChapter': exportIncludeOriginalChapter,
        'exportIncludeStoryState': exportIncludeStoryState,
        'exportIncludeTurnStates': exportIncludeTurnStates,
        'exportCopyAllButton': exportCopyAllButton,
        'exportDialogTitle': exportDialogTitle,
        'exportFailedPrefix': exportFailedPrefix,
        'apiSettingsTitle': apiSettingsTitle,
        'apiSettingsSubtitle': apiSettingsSubtitle,
        'apiBaseUrlLabel': apiBaseUrlLabel,
        'apiKeyLabel': apiKeyLabel,
        'apiKeyHint': apiKeyHint,
        'apiModelLabel': apiModelLabel,
        'apiPersonaLabel': apiPersonaLabel,
        'apiPresetOllama': apiPresetOllama,
        'apiTestConnectionButton': apiTestConnectionButton,
        'apiSaveButton': apiSaveButton,
        'apiConfigSavedToast': apiConfigSavedToast,
      });
}
