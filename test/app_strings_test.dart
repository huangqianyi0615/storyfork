import 'package:flutter_test/flutter_test.dart';
import 'package:storyfork/core/l10n/app_strings.dart';

void main() {
  group('AppLocale', () {
    test('exposes zh and en locales with metadata', () {
      expect(AppLocale.values, [AppLocale.zh, AppLocale.en]);
      expect(AppLocale.zh.languageCode, 'zh');
      expect(AppLocale.en.languageCode, 'en');
      expect(AppLocale.zh.displayName.trim(), isNotEmpty);
      expect(AppLocale.en.displayName.trim(), isNotEmpty);
    });

    test('parses locale codes cleanly with zh fallback', () {
      expect(AppLocale.fromCode('en'), AppLocale.en);
      expect(AppLocale.fromCode('EN-US'), AppLocale.en);
      expect(AppLocale.fromCode('en_GB'), AppLocale.en);
      expect(AppLocale.fromCode('zh'), AppLocale.zh);
      expect(AppLocale.fromCode('zh-CN'), AppLocale.zh);
      expect(AppLocale.fromCode('fr'), AppLocale.zh);
      expect(AppLocale.fromCode(''), AppLocale.zh);
      expect(AppLocale.fromCode(null), AppLocale.zh);
    });
  });

  group('AppStrings catalog parity & integrity', () {
    final zhMap = AppStrings.zh.toMap();
    final enMap = AppStrings.en.toMap();

    test('AppStrings.of resolves to static zh and en instances', () {
      expect(identical(AppStrings.of(AppLocale.zh), AppStrings.zh), isTrue);
      expect(identical(AppStrings.of(AppLocale.en), AppStrings.en), isTrue);
      expect(AppStrings.zh.locale, AppLocale.zh);
      expect(AppStrings.en.locale, AppLocale.en);
    });

    test('contains at least 35 named UI fields with identical zh and en keys', () {
      expect(zhMap.length, greaterThanOrEqualTo(35));
      expect(enMap.length, equals(zhMap.length));
      expect(zhMap.keys.toSet(), equals(enMap.keys.toSet()));
      expect(zhMap.keys.toList(), equals(enMap.keys.toList()));
    });

    test('all zh and en values are non-empty, trimmed, and free of placeholders', () {
      final placeholderPattern = RegExp(
        r'\b(TODO|TBD|FIXME|XXX|PLACEHOLDER)\b|\?\?\?|\{[a-zA-Z0-9_]+\}',
        caseSensitive: false,
      );

      for (final entry in <MapEntry<String, Map<String, String>>>[
        MapEntry('zh', zhMap),
        MapEntry('en', enMap),
      ]) {
        final localeName = entry.key;
        for (final field in entry.value.entries) {
          final key = field.key;
          final value = field.value;

          expect(
            value.trim(),
            isNotEmpty,
            reason: '$localeName.$key must not be empty',
          );
          expect(
            value,
            equals(value.trim()),
            reason: '$localeName.$key must not have leading/trailing whitespace',
          );
          expect(
            placeholderPattern.hasMatch(value),
            isFalse,
            reason: '$localeName.$key contains an unresolved placeholder: "$value"',
          );
        }
      }
    });

    test('en catalog contains no CJK characters and actually translates zh copy', () {
      final cjkPattern = RegExp(r'[\u4E00-\u9FFF]');
      var translatedCount = 0;

      for (final key in zhMap.keys) {
        final zhVal = zhMap[key]!;
        final enVal = enMap[key]!;

        expect(
          cjkPattern.hasMatch(enVal),
          isFalse,
          reason: 'en.$key unexpectedly contains CJK text: "$enVal"',
        );
        if (zhVal != enVal) {
          translatedCount++;
        }
      }

      // Almost all strings should differ between zh and en (only brand/protocol nouns match).
      expect(translatedCount, greaterThan(zhMap.length - 8));
    });

    test('toMap returns an unmodifiable map', () {
      expect(() => AppStrings.zh.toMap()['appName'] = 'Mutated', throwsUnsupportedError);
      expect(() => AppStrings.en.toMap()['newKey'] = 'Injected', throwsUnsupportedError);
    });
  });

  group('AppStrings parameterized formatters', () {
    test('formats booksCount and chaptersCount with proper English singular/plural', () {
      expect(AppStrings.zh.booksCount(0), '0 册');
      expect(AppStrings.zh.booksCount(1), '1 册');
      expect(AppStrings.zh.booksCount(5), '5 册');

      expect(AppStrings.en.booksCount(0), '0 books');
      expect(AppStrings.en.booksCount(1), '1 book');
      expect(AppStrings.en.booksCount(5), '5 books');

      expect(AppStrings.zh.chaptersCount(1), '共 1 章');
      expect(AppStrings.zh.chaptersCount(42), '共 42 章');

      expect(AppStrings.en.chaptersCount(0), '0 chapters');
      expect(AppStrings.en.chaptersCount(1), '1 chapter');
      expect(AppStrings.en.chaptersCount(42), '42 chapters');
    });

    test('formats chapter progress and compact chapter progress', () {
      expect(AppStrings.zh.chapterProgress(3, 12), '第 3 / 12 章');
      expect(AppStrings.en.chapterProgress(3, 12), 'Chapter 3 of 12');

      expect(AppStrings.zh.chapterProgressCompact(3, 12), '3/12章');
      expect(AppStrings.en.chapterProgressCompact(3, 12), '3/12 ch');
    });

    test('formats branchesCount, turnsCount, summaries, and headers', () {
      expect(AppStrings.zh.branchesCount(2), '⚡ 2 条平行世界');
      expect(AppStrings.en.branchesCount(1), '⚡ 1 branch');
      expect(AppStrings.en.branchesCount(3), '⚡ 3 branches');

      expect(AppStrings.zh.turnsCount(1), '1 幕');
      expect(AppStrings.zh.turnsCount(6), '6 幕');
      expect(AppStrings.en.turnsCount(1), '1 turn');
      expect(AppStrings.en.turnsCount(6), '6 turns');

      expect(AppStrings.zh.branchTurnsSummary(4), '已推演 4 幕平行剧情');
      expect(AppStrings.en.branchTurnsSummary(1), '1 parallel turn played');
      expect(AppStrings.en.branchTurnsSummary(4), '4 parallel turns played');

      expect(AppStrings.zh.parallelDivergedHeader(2), '平行世界 · 偏离 2 幕');
      expect(AppStrings.en.parallelDivergedHeader(1), 'Parallel World · 1 turn diverged');
      expect(AppStrings.en.parallelDivergedHeader(2), 'Parallel World · 2 turns diverged');

      expect(AppStrings.zh.turnBannerLabel(3), '第 3 幕');
      expect(AppStrings.en.turnBannerLabel(3), 'Turn 3');
    });

    test('formats tooltips, import/export toasts, file buttons, and affinity deltas', () {
      expect(
        AppStrings.zh.cycleThemeTooltip(AppStrings.zh.paperThemeRicePaper),
        '切换纸张主题（当前：宣纸白）',
      );
      expect(
        AppStrings.en.cycleThemeTooltip(AppStrings.en.paperThemeInkNight),
        'Switch paper theme (Current: Ink Night)',
      );

      expect(
        AppStrings.zh.novelImportedToast('雪中悍刀行', 'GBK', 18),
        '已上架《雪中悍刀行》（GBK），共 18 章',
      );
      expect(
        AppStrings.en.novelImportedToast('Dune', 'EPUB', 1),
        'Added "Dune" (EPUB) · 1 chapter',
      );

      expect(AppStrings.zh.exportMetaBadge(3, 1500), '3 幕 · 1500 字');
      expect(AppStrings.en.exportMetaBadge(1, 820), '1 turn · 820 chars');

      expect(AppStrings.zh.copiedMarkdownToast(2, 960), '已一键复制 Markdown（2 幕 · 960 字）');
      expect(AppStrings.en.copiedMarkdownToast(2, 960), 'Copied Markdown (2 turns · 960 chars)');

      expect(AppStrings.zh.copiedExportToast('Markdown', 960), '已复制 Markdown 全文（共 960 字）到剪贴板');
      expect(AppStrings.en.copiedExportToast('Plain Text', 960), 'Copied Plain Text (960 chars) to clipboard');

      expect(AppStrings.zh.saveAsExtensionButton('md'), '保存为 .md');
      expect(AppStrings.zh.saveAsExtensionButton('.txt'), '保存为 .txt');
      expect(AppStrings.en.saveAsExtensionButton('md'), 'Save as .md');
      expect(AppStrings.en.saveAsExtensionButton('.txt'), 'Save as .txt');

      expect(AppStrings.zh.exportedFileToast('branch.md'), '已导出《branch.md》');
      expect(AppStrings.en.exportedFileToast('branch.md'), 'Exported "branch.md"');

      expect(AppStrings.zh.affinityDeltaLabel(15), '+15');
      expect(AppStrings.zh.affinityDeltaLabel(0), '0');
      expect(AppStrings.en.affinityDeltaLabel(-10), '-10');
    });
  });
}
