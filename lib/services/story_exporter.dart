import '../models/story_models.dart';

enum ExportFormat {
  markdown(
    label: 'Markdown',
    extension: 'md',
    mimeType: 'text/markdown',
    description: '适合发小红书图文、导入 Obsidian/Notion 二创整理',
  ),
  plainText(
    label: '纯文本 TXT',
    extension: 'txt',
    mimeType: 'text/plain',
    description: '无标记纯净排版，适合直接阅读或导入回任意阅读器',
  );

  final String label;
  final String extension;
  final String mimeType;
  final String description;

  const ExportFormat({
    required this.label,
    required this.extension,
    required this.mimeType,
    required this.description,
  });
}

/// Immutable summary metrics for a parallel-world [ForkBranch].
class BranchExportMetrics {
  final int turnCount;
  final int totalChars;
  final int estimatedReadingMinutes;
  final int characterCount;
  final int choiceCount;

  const BranchExportMetrics({
    required this.turnCount,
    required this.totalChars,
    required this.estimatedReadingMinutes,
    required this.characterCount,
    required this.choiceCount,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BranchExportMetrics &&
            other.turnCount == turnCount &&
            other.totalChars == totalChars &&
            other.estimatedReadingMinutes == estimatedReadingMinutes &&
            other.characterCount == characterCount &&
            other.choiceCount == choiceCount);
  }

  @override
  int get hashCode => Object.hash(
        turnCount,
        totalChars,
        estimatedReadingMinutes,
        characterCount,
        choiceCount,
      );

  @override
  String toString() =>
      'BranchExportMetrics(turnCount: $turnCount, totalChars: $totalChars, '
      'estimatedReadingMinutes: $estimatedReadingMinutes, '
      'characterCount: $characterCount, choiceCount: $choiceCount)';
}

/// Pure-Dart formatter that turns a parallel-world [ForkBranch], its original
/// chapter context, and RPG character states into clean Markdown or plain text.
class StoryExporter {
  static final RegExp _whitespacePattern = RegExp(r'[\s\u00A0\u3000]+');

  /// Computes pure-Dart summary metrics for a parallel-world [branch].
  static BranchExportMetrics computeBranchMetrics(ForkBranch branch) {
    final turnCount = branch.turns.length;
    var totalChars = 0;
    var choiceCount = 0;

    for (final turn in branch.turns) {
      final compactNarrative =
          turn.narrative.replaceAll(_whitespacePattern, '');
      totalChars += compactNarrative.runes.length;

      for (final choice in turn.choices) {
        if (choice.trim().isNotEmpty) {
          choiceCount++;
        }
      }
    }

    final estimatedReadingMinutes =
        totalChars == 0 ? 0 : ((totalChars + 449) ~/ 450);

    final latestState = branch.latestState;
    final uniqueCharacters = <String>{};
    if (latestState != null) {
      for (final character in latestState.characters) {
        final name = _sanitizeInline(character.name);
        if (name.isNotEmpty) {
          uniqueCharacters.add(name);
        }
      }
    }

    return BranchExportMetrics(
      turnCount: turnCount,
      totalChars: totalChars,
      estimatedReadingMinutes: estimatedReadingMinutes,
      characterCount: uniqueCharacters.length,
      choiceCount: choiceCount,
    );
  }

  /// Formats a concise badge string summarizing [branch] metrics.
  static String formatMetricsBadge(ForkBranch branch) {
    final m = computeBranchMetrics(branch);
    if (m.turnCount == 0) {
      return '0 幕 · 暂无推演';
    }
    return '${m.turnCount} 幕 · ${m.totalChars} 字 · 约 ${m.estimatedReadingMinutes} 分钟';
  }

  /// Formats a parallel-world [branch] directly into structured Markdown.
  static String exportToMarkdown({
    required ForkBranch branch,
    String? novelTitle,
    String? novelAuthor,
    Chapter? originalChapter,
    bool includeExcerpt = true,
    bool includeOriginalChapter = false,
    bool includeStoryState = true,
    bool includeTurnStates = false,
    bool includeChoices = false,
  }) {
    return _formatMarkdown(
      branch: branch,
      novelTitle: novelTitle,
      novelAuthor: novelAuthor,
      originalChapter: originalChapter,
      includeExcerpt: includeExcerpt,
      includeOriginalChapter: includeOriginalChapter,
      includeStoryState: includeStoryState,
      includeTurnStates: includeTurnStates,
      includeChoices: includeChoices,
    );
  }

  static String formatBranch({
    required ForkBranch branch,
    required ExportFormat format,
    String? novelTitle,
    String? novelAuthor,
    Chapter? originalChapter,
    bool includeExcerpt = true,
    bool includeOriginalChapter = false,
    bool includeStoryState = true,
    bool includeTurnStates = false,
    bool includeChoices = false,
  }) {
    return switch (format) {
      ExportFormat.markdown => _formatMarkdown(
          branch: branch,
          novelTitle: novelTitle,
          novelAuthor: novelAuthor,
          originalChapter: originalChapter,
          includeExcerpt: includeExcerpt,
          includeOriginalChapter: includeOriginalChapter,
          includeStoryState: includeStoryState,
          includeTurnStates: includeTurnStates,
          includeChoices: includeChoices,
        ),
      ExportFormat.plainText => _formatPlainText(
          branch: branch,
          novelTitle: novelTitle,
          novelAuthor: novelAuthor,
          originalChapter: originalChapter,
          includeExcerpt: includeExcerpt,
          includeOriginalChapter: includeOriginalChapter,
          includeStoryState: includeStoryState,
          includeTurnStates: includeTurnStates,
          includeChoices: includeChoices,
        ),
    };
  }

  static String suggestedFileName({
    required ForkBranch branch,
    required ExportFormat format,
    String? novelTitle,
  }) {
    final safeBase = _buildSafeFileBase(
      branch: branch,
      novelTitle: novelTitle,
      suffix: '平行世界',
    );
    return '$safeBase.${format.extension}';
  }

  /// Generates a sanitized `.png` file name for a shareable story card,
  /// reusing the same illegal-character cleanup and 48-rune clipping rules.
  static String suggestedCardFileName({
    required ForkBranch branch,
    String? novelTitle,
  }) {
    final safeBase = _buildSafeFileBase(
      branch: branch,
      novelTitle: novelTitle,
      suffix: '故事卡片',
    );
    return '$safeBase.png';
  }

  /// Extracts a clean narrative excerpt from the latest non-empty turn of
  /// [branch], clipping safely on Unicode runes so surrogate pairs are never
  /// split. Returns a friendly fallback string when [branch] has no narrative.
  static String extractCardExcerpt(ForkBranch branch, {int maxChars = 140}) {
    const emptyFallback = '尚未展开平行世界推演，静待你的第一次抉择。';
    if (maxChars <= 0) return '';

    String? source;
    for (var i = branch.turns.length - 1; i >= 0; i--) {
      final normalized = _normalizeCardText(branch.turns[i].narrative);
      if (normalized.isNotEmpty) {
        source = normalized;
        break;
      }
    }

    final text = source ?? emptyFallback;
    final runes = text.runes.toList(growable: false);
    if (runes.length <= maxChars) {
      return text;
    }
    if (maxChars == 1) {
      return String.fromCharCodes(runes.take(1));
    }
    final clipped =
        String.fromCharCodes(runes.take(maxChars - 1)).trimRight();
    return '$clipped…';
  }

  static String _buildSafeFileBase({
    required ForkBranch branch,
    required String suffix,
    String? novelTitle,
  }) {
    final prefix = _sanitizeInline(novelTitle, fallback: 'StoryFork');
    final chapter = _sanitizeInline(branch.chapterTitle, fallback: '平行世界');
    final raw = '${prefix}_${chapter}_$suffix';
    final sanitized = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n]+'), '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final runes = sanitized.runes.toList(growable: false);
    final clipped = runes.length > 48
        ? String.fromCharCodes(runes.take(48)).replaceAll(RegExp(r'_+$'), '')
        : sanitized;
    return clipped.isEmpty ? 'storyfork_branch' : clipped;
  }

  static String _normalizeCardText(String value) {
    final normalized = _normalizeMultiline(value);
    if (normalized.isEmpty) return '';
    final lines = normalized
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t\u00A0\u3000]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    return lines.join('\n');
  }

  static String _formatMarkdown({
    required ForkBranch branch,
    String? novelTitle,
    String? novelAuthor,
    Chapter? originalChapter,
    required bool includeExcerpt,
    required bool includeOriginalChapter,
    required bool includeStoryState,
    required bool includeTurnStates,
    required bool includeChoices,
  }) {
    final buf = StringBuffer();
    final bookName = _sanitizeInline(novelTitle, fallback: '原著小说');
    final authorName = _sanitizeInline(novelAuthor);
    final chapterTitle = _sanitizeInline(
      branch.chapterTitle.trim().isNotEmpty
          ? branch.chapterTitle
          : originalChapter?.title,
      fallback: '未命名章节',
    );
    final branchTitle = _sanitizeInline(branch.title);

    buf.writeln('# 《$bookName》平行世界改写');
    buf.writeln();
    if (authorName.isNotEmpty) {
      buf.writeln('- **原著作者**：$authorName');
    }
    buf.writeln('- **原著分叉章节**：$chapterTitle');
    if (branchTitle.isNotEmpty && branchTitle != chapterTitle) {
      buf.writeln('- **平行分支**：$branchTitle');
    }
    buf.writeln('- **已推演幕数**：${branch.turns.length} 幕');
    buf.writeln('- **最后更新**：${_formatTimestamp(branch.updatedAt)}');

    final state = branch.latestState;
    if (includeStoryState && state != null) {
      buf.writeln();
      buf.writeln('## 当前局势档案');
      buf.writeln();
      buf.writeln(
        '- **主角状态**：${_sanitizeInline(state.protagonistStatus, fallback: '局势初变')}',
      );
      final location = _sanitizeInline(state.location);
      if (location.isNotEmpty) {
        buf.writeln('- **所处地点**：$location');
      }
      final assets = state.assets
          .map(_sanitizeInline)
          .where((item) => item.isNotEmpty)
          .toList();
      if (assets.isNotEmpty) {
        buf.writeln('- **持有筹码**：${assets.join('、')}');
      }
      if (state.characters.isNotEmpty) {
        buf.writeln();
        buf.writeln('| 关键人物 | 当前态度 | 好感度 | 最近变动 |');
        buf.writeln('| --- | --- | :---: | :---: |');
        for (final c in state.characters) {
          final name = _escapeTableCell(c.name);
          final attitude = _escapeTableCell(c.attitude);
          final deltaText = _formatDelta(c.delta);
          buf.writeln('| $name | $attitude | ${c.affinity} | $deltaText |');
        }
      }
    }

    if (includeOriginalChapter &&
        originalChapter != null &&
        originalChapter.content.trim().isNotEmpty) {
      buf.writeln();
      final origTitle = _sanitizeInline(originalChapter.title, fallback: chapterTitle);
      buf.writeln('## 原著章节原文：$origTitle');
      buf.writeln();
      _writeBlockquote(buf, originalChapter.content);
    }

    if (includeExcerpt && branch.originalExcerpt.trim().isNotEmpty) {
      buf.writeln();
      buf.writeln('## 原著切入锚点');
      buf.writeln();
      _writeBlockquote(buf, branch.originalExcerpt);
    }

    buf.writeln();
    buf.writeln('---');

    if (branch.turns.isEmpty) {
      buf.writeln();
      buf.writeln('*尚未开始平行世界推演*');
    } else {
      for (var i = 0; i < branch.turns.length; i++) {
        final turn = branch.turns[i];
        final action = _sanitizeInline(turn.userAction, fallback: '自由推演');
        buf.writeln();
        buf.writeln('## 第 ${i + 1} 幕：$action');
        buf.writeln();
        final narrative = _normalizeMultiline(turn.narrative);
        buf.writeln(narrative.isEmpty ? '*（本幕暂无正文）*' : narrative);

        if (includeTurnStates && turn.storyState != null) {
          buf.writeln();
          buf.writeln('> **本幕角色状态**：${_formatStateSummaryLine(turn.storyState!)}');
        }

        if (includeChoices) {
          final validChoices = turn.choices
              .map(_sanitizeInline)
              .where((c) => c.isNotEmpty)
              .toList();
          if (validChoices.isNotEmpty) {
            buf.writeln();
            buf.writeln('**本幕后续命运分支：**');
            for (var j = 0; j < validChoices.length; j++) {
              buf.writeln('- 选项 ${j + 1}：${validChoices[j]}');
            }
          }
        }
      }
    }

    buf.writeln();
    buf.writeln('---');
    buf.writeln('*由 StoryFork 开源穿书阅读器生成 · 不破坏原著的平行宇宙*');

    return buf.toString().trimRight();
  }

  static String _formatPlainText({
    required ForkBranch branch,
    String? novelTitle,
    String? novelAuthor,
    Chapter? originalChapter,
    required bool includeExcerpt,
    required bool includeOriginalChapter,
    required bool includeStoryState,
    required bool includeTurnStates,
    required bool includeChoices,
  }) {
    final buf = StringBuffer();
    final bookName = _sanitizeInline(novelTitle, fallback: '原著小说');
    final authorName = _sanitizeInline(novelAuthor);
    final chapterTitle = _sanitizeInline(
      branch.chapterTitle.trim().isNotEmpty
          ? branch.chapterTitle
          : originalChapter?.title,
      fallback: '未命名章节',
    );

    buf.writeln('《$bookName》平行世界改写');
    if (authorName.isNotEmpty) {
      buf.writeln('原著作者：$authorName');
    }
    buf.writeln('原著分叉章节：$chapterTitle');
    buf.writeln('已推演幕数：${branch.turns.length} 幕');
    buf.writeln('最后更新：${_formatTimestamp(branch.updatedAt)}');

    final state = branch.latestState;
    if (includeStoryState && state != null) {
      buf.writeln();
      buf.writeln('【当前局势档案】');
      buf.writeln(
        '主角状态：${_sanitizeInline(state.protagonistStatus, fallback: '局势初变')}',
      );
      final location = _sanitizeInline(state.location);
      if (location.isNotEmpty) {
        buf.writeln('所处地点：$location');
      }
      final assets = state.assets
          .map(_sanitizeInline)
          .where((item) => item.isNotEmpty)
          .toList();
      if (assets.isNotEmpty) {
        buf.writeln('持有筹码：${assets.join('、')}');
      }
      if (state.characters.isNotEmpty) {
        final summary = state.characters.map((c) {
          final delta = c.delta > 0
              ? ' (+${c.delta})'
              : c.delta < 0
                  ? ' (${c.delta})'
                  : '';
          final name = _sanitizeInline(c.name, fallback: '未知人物');
          final attitude = _sanitizeInline(c.attitude, fallback: '观望');
          return '$name[$attitude · 好感${c.affinity}$delta]';
        }).join('；');
        buf.writeln('人物关系：$summary');
      }
    }

    if (includeOriginalChapter &&
        originalChapter != null &&
        originalChapter.content.trim().isNotEmpty) {
      buf.writeln();
      final origTitle = _sanitizeInline(originalChapter.title, fallback: chapterTitle);
      buf.writeln('【原著章节原文：$origTitle】');
      buf.writeln(_normalizeMultiline(originalChapter.content));
    }

    if (includeExcerpt && branch.originalExcerpt.trim().isNotEmpty) {
      buf.writeln();
      buf.writeln('【原著切入锚点】');
      buf.writeln(_normalizeMultiline(branch.originalExcerpt));
    }

    buf.writeln();
    buf.writeln('========================================');

    if (branch.turns.isEmpty) {
      buf.writeln();
      buf.writeln('尚未开始平行世界推演');
      buf.writeln();
      buf.writeln('----------------------------------------');
    } else {
      for (var i = 0; i < branch.turns.length; i++) {
        final turn = branch.turns[i];
        final action = _sanitizeInline(turn.userAction, fallback: '自由推演');
        buf.writeln();
        buf.writeln('第 ${i + 1} 幕：$action');
        buf.writeln();
        final narrative = _normalizeMultiline(turn.narrative);
        buf.writeln(narrative.isEmpty ? '（本幕暂无正文）' : narrative);

        if (includeTurnStates && turn.storyState != null) {
          buf.writeln();
          buf.writeln('本幕角色状态：${_formatStateSummaryLine(turn.storyState!)}');
        }

        if (includeChoices) {
          final validChoices = turn.choices
              .map(_sanitizeInline)
              .where((c) => c.isNotEmpty)
              .toList();
          if (validChoices.isNotEmpty) {
            buf.writeln();
            buf.writeln('本幕后续命运分支：');
            for (var j = 0; j < validChoices.length; j++) {
              buf.writeln('  ${j + 1}. ${validChoices[j]}');
            }
          }
        }

        buf.writeln();
        buf.writeln('----------------------------------------');
      }
    }

    buf.writeln('由 StoryFork 开源穿书阅读器导出');

    return buf.toString().trimRight();
  }

  static void _writeBlockquote(StringBuffer buf, String content) {
    final normalized = _normalizeMultiline(content);
    for (final line in normalized.split('\n')) {
      buf.writeln(line.trim().isEmpty ? '>' : '> $line');
    }
  }

  static String _formatStateSummaryLine(StoryState state) {
    final parts = <String>[
      '主角：${_sanitizeInline(state.protagonistStatus, fallback: '局势初变')}',
    ];
    final location = _sanitizeInline(state.location);
    if (location.isNotEmpty) {
      parts.add('地点：$location');
    }
    final assets = state.assets
        .map(_sanitizeInline)
        .where((item) => item.isNotEmpty)
        .toList();
    if (assets.isNotEmpty) {
      parts.add('筹码：${assets.join('、')}');
    }
    if (state.characters.isNotEmpty) {
      final chars = state.characters.map((c) {
        final name = _sanitizeInline(c.name, fallback: '未知人物');
        final attitude = _sanitizeInline(c.attitude, fallback: '观望');
        final deltaPart = c.delta == 0 ? '' : '，${_formatDelta(c.delta)}';
        return '$name（$attitude，好感 ${c.affinity}$deltaPart）';
      }).join('；');
      parts.add('人物：$chars');
    }
    return parts.join('｜');
  }

  static String _formatDelta(int delta) {
    if (delta > 0) return '+$delta';
    if (delta < 0) return '$delta';
    return '0';
  }

  static String _sanitizeInline(String? value, {String fallback = ''}) {
    if (value == null) return fallback;
    final cleaned = value
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return cleaned.isEmpty ? fallback : cleaned;
  }

  static String _escapeTableCell(String value) {
    return _sanitizeInline(value, fallback: '-').replaceAll('|', r'\|');
  }

  static String _normalizeMultiline(String value) {
    return value.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  }

  static String _formatTimestamp(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}
