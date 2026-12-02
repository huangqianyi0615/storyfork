import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyfork/core/state/app_controller.dart';
import 'package:storyfork/core/theme/storyfork_theme.dart';
import 'package:storyfork/features/story_fork/export_branch_sheet.dart';
import 'package:storyfork/features/story_fork/story_fork_screen.dart';
import 'package:storyfork/models/story_models.dart';
import 'package:storyfork/services/story_exporter.dart';

void main() {
  final sampleChapter = const Chapter(
    title: '第一章 演武场退婚',
    content: '青石演武场上风声猎猎。\r\n\r\n苏清婉缓步走上高台，取出退婚书。',
  );

  final multiTurnBranch = ForkBranch(
    id: 'branch_md_01',
    novelId: 'novel_md_01',
    chapterIndex: 0,
    chapterTitle: '第一章 演武场退婚',
    title: '掀桌反杀线',
    originalExcerpt: '【前文回顾】林尘遭退婚。\r\n\r\n【当前章节】苏清婉冷眼看着林尘。',
    updatedAt: DateTime(2026, 11, 27, 9, 5),
    turns: [
      ForkTurn(
        userAction: '直接掀桌子硬刚，当众退婚',
        narrative: '林尘抬手一拍石桌，青石应声碎裂。\r\n\r\n满座哗然。',
        choices: const ['追问玉佩来历', '转身离去', '索要丹药补偿'],
        storyState: const StoryState(
          protagonistStatus: '炼气四层 · 气势暴涨',
          location: '青云宗演武场',
          assets: ['养魂残玉', '三品聚气丹'],
          characters: [
            CharacterStatus(name: '苏清婉', attitude: '惊怒交加', affinity: -35, delta: -25),
            CharacterStatus(name: '长老赵玄', attitude: '暗自赞赏', affinity: 20, delta: 15),
            CharacterStatus(name: '杂役小舟', attitude: '围观吃瓜', affinity: 5, delta: 0),
          ],
        ),
        createdAt: DateTime(2026, 11, 27, 9, 1),
      ),
      ForkTurn(
        userAction: '揭穿养魂佩实为残缺魔器',
        narrative: '林尘指尖弹出一缕灵火，玉佩表面顿时浮现暗红裂纹。',
        choices: const ['逼问幕后黑手', '趁乱离开演武场'],
        storyState: const StoryState(
          protagonistStatus: '炼气四层 · 掌握主动',
          location: '青云宗演武场高台',
          assets: ['养魂残玉', '三品聚气丹', '长老令牌'],
          characters: [
            CharacterStatus(name: '苏清婉', attitude: '脸色惨白', affinity: -60, delta: -25),
            CharacterStatus(name: '长老赵玄', attitude: '肃然起敬', affinity: 45, delta: 25),
          ],
        ),
        createdAt: DateTime(2026, 11, 27, 9, 5),
      ),
    ],
  );

  group('StoryExporter.exportToMarkdown', () {
    test('assembles metadata, character state table, original excerpt, and multi-turn branch', () {
      final md = StoryExporter.exportToMarkdown(
        branch: multiTurnBranch,
        novelTitle: '青云宗外门',
        novelAuthor: '墨染青衫',
        originalChapter: sampleChapter,
      );

      expect(md, contains('# 《青云宗外门》平行世界改写'));
      expect(md, contains('- **原著作者**：墨染青衫'));
      expect(md, contains('- **原著分叉章节**：第一章 演武场退婚'));
      expect(md, contains('- **平行分支**：掀桌反杀线'));
      expect(md, contains('- **已推演幕数**：2 幕'));
      expect(md, contains('- **最后更新**：2026-11-27 09:05'));

      // Latest story state
      expect(md, contains('## 当前局势档案'));
      expect(md, contains('- **主角状态**：炼气四层 · 掌握主动'));
      expect(md, contains('- **所处地点**：青云宗演武场高台'));
      expect(md, contains('- **持有筹码**：养魂残玉、三品聚气丹、长老令牌'));
      expect(md, contains('| 苏清婉 | 脸色惨白 | -60 | -25 |'));
      expect(md, contains('| 长老赵玄 | 肃然起敬 | 45 | +25 |'));

      // Excerpt blockquote normalized without \r
      expect(md, contains('## 原著切入锚点'));
      expect(md, contains('> 【前文回顾】林尘遭退婚。\n>\n> 【当前章节】苏清婉冷眼看着林尘。'));
      expect(md, isNot(contains('\r')));

      // Turns in sequence
      expect(md, contains('## 第 1 幕：直接掀桌子硬刚，当众退婚'));
      expect(md, contains('## 第 2 幕：揭穿养魂佩实为残缺魔器'));
      expect(md.indexOf('## 第 1 幕'), lessThan(md.indexOf('## 第 2 幕')));

      // Optional blocks disabled by default
      expect(md, isNot(contains('## 原著章节原文')));
      expect(md, isNot(contains('本幕角色状态')));
      expect(md, isNot(contains('本幕后续命运分支')));
    });

    test('includes original chapter, per-turn states, and choices when enabled', () {
      final md = StoryExporter.exportToMarkdown(
        branch: multiTurnBranch,
        novelTitle: '青云宗外门',
        originalChapter: sampleChapter,
        includeOriginalChapter: true,
        includeTurnStates: true,
        includeChoices: true,
      );

      expect(md, contains('## 原著章节原文：第一章 演武场退婚'));
      expect(md, contains('> 青石演武场上风声猎猎。\n>\n> 苏清婉缓步走上高台，取出退婚书。'));
      expect(
        md,
        contains(
          '> **本幕角色状态**：主角：炼气四层 · 气势暴涨｜地点：青云宗演武场｜筹码：养魂残玉、三品聚气丹｜人物：苏清婉（惊怒交加，好感 -35，-25）；长老赵玄（暗自赞赏，好感 20，+15）；杂役小舟（围观吃瓜，好感 5）',
        ),
      );
      expect(md, contains('**本幕后续命运分支：**'));
      expect(md, contains('- 选项 1：追问玉佩来历'));
      expect(md, contains('- 选项 2：趁乱离开演武场'));
    });

    test('escapes Markdown table pipes and normalizes multiline headings safely', () {
      final dirtyBranch = ForkBranch(
        id: 'branch_dirty',
        novelId: 'novel_dirty',
        chapterIndex: 0,
        chapterTitle: '第三章\r\n暗流涌动',
        title: '第三章\r\n暗流涌动',
        originalExcerpt: '原著片段\r第二行',
        updatedAt: DateTime(2026, 11, 27, 18, 0),
        turns: [
          ForkTurn(
            userAction: '冷笑一声\n亮出底牌',
            narrative: '   正文第一段\r\n正文第二段   ',
            choices: const ['  ', '继续追击\n不留后路'],
            storyState: const StoryState(
              protagonistStatus: '重伤\n反杀',
              location: '  秘境入口\r\n石门前 ',
              assets: ['  ', '断剑 | 残片'],
              characters: [
                CharacterStatus(
                  name: '黑衣人|首领',
                  attitude: '震惊\n警惕|戒备',
                  affinity: -80,
                  delta: 0,
                ),
              ],
            ),
            createdAt: DateTime(2026, 11, 27, 18, 0),
          ),
        ],
      );

      final md = StoryExporter.exportToMarkdown(
        branch: dirtyBranch,
        novelTitle: '  ',
        includeChoices: true,
      );

      expect(md, contains('# 《原著小说》平行世界改写'));
      expect(md, contains('- **原著分叉章节**：第三章 暗流涌动'));
      // Branch title identical to chapter title is not duplicated
      expect(md, isNot(contains('- **平行分支**')));
      expect(md, contains('- **主角状态**：重伤 反杀'));
      expect(md, contains('- **所处地点**：秘境入口 石门前'));
      expect(md, contains('- **持有筹码**：断剑 | 残片'));
      expect(md, contains(r'| 黑衣人\|首领 | 震惊 警惕\|戒备 | -80 | 0 |'));
      expect(md, contains('## 第 1 幕：冷笑一声 亮出底牌'));
      expect(md, contains('正文第一段\n正文第二段'));
      expect(md, contains('- 选项 1：继续追击 不留后路'));
      expect(md, isNot(contains('\r')));
    });

    test('handles empty turns and null story states gracefully', () {
      final emptyBranch = ForkBranch(
        id: 'branch_empty',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '',
        title: '',
        originalExcerpt: '',
        turns: const [],
        updatedAt: DateTime(2026, 11, 27, 12, 0),
      );

      final md = StoryExporter.exportToMarkdown(branch: emptyBranch);
      expect(md, contains('- **原著分叉章节**：未命名章节'));
      expect(md, contains('- **已推演幕数**：0 幕'));
      expect(md, isNot(contains('## 当前局势档案')));
      expect(md, isNot(contains('## 原著切入锚点')));
      expect(md, contains('*尚未开始平行世界推演*'));
    });

    test('falls back to latest non-null storyState from earlier turn', () {
      final branch = ForkBranch(
        id: 'branch_fallback_state',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '第二章',
        title: '第二章 · 平行世界',
        originalExcerpt: '原著片段',
        updatedAt: DateTime(2026, 11, 27, 14, 0),
        turns: [
          ForkTurn(
            userAction: '第一幕行动',
            narrative: '第一幕正文',
            choices: const ['继续'],
            storyState: const StoryState(
              protagonistStatus: '初窥门径',
              characters: [
                CharacterStatus(name: '师姐', attitude: '欣赏', affinity: 30, delta: 10),
              ],
            ),
            createdAt: DateTime(2026, 11, 27, 13, 50),
          ),
          ForkTurn(
            userAction: '第二幕行动',
            narrative: '',
            choices: const [],
            storyState: null,
            createdAt: DateTime(2026, 11, 27, 14, 0),
          ),
        ],
      );

      final md = StoryExporter.exportToMarkdown(branch: branch);
      expect(md, contains('- **主角状态**：初窥门径'));
      expect(md, contains('| 师姐 | 欣赏 | 30 | +10 |'));
      expect(md, contains('*（本幕暂无正文）*'));
    });
  });

  group('StoryExporter plain text & suggestedFileName', () {
    test('formats plain text with turn states and original chapter without Markdown syntax', () {
      final txt = StoryExporter.formatBranch(
        branch: multiTurnBranch,
        format: ExportFormat.plainText,
        novelTitle: '青云宗外门',
        novelAuthor: '墨染青衫',
        originalChapter: sampleChapter,
        includeOriginalChapter: true,
        includeTurnStates: true,
        includeChoices: true,
      );

      expect(txt, contains('《青云宗外门》平行世界改写'));
      expect(txt, contains('原著作者：墨染青衫'));
      expect(txt, contains('【原著章节原文：第一章 演武场退婚】'));
      expect(txt, contains('本幕角色状态：主角：炼气四层 · 气势暴涨'));
      expect(txt, contains('本幕后续命运分支：'));
      expect(txt, isNot(contains('## ')));
      expect(txt, isNot(contains('| --- |')));
      expect(txt, isNot(contains('\r')));
    });

    test('clips long titles with emoji safely without splitting surrogate pairs', () {
      final longBranch = ForkBranch(
        id: 'branch_long',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '🔥⚡第一章超长章节标题测试_一二三四五六七八九十_再加很多很多字确保超过四十八字符上限',
        title: '平行世界',
        originalExcerpt: '',
        turns: const [],
        updatedAt: DateTime(2026, 11, 27, 15, 0),
      );

      final name = StoryExporter.suggestedFileName(
        branch: longBranch,
        format: ExportFormat.markdown,
        novelTitle: '🌟穿书测试小说',
      );

      expect(name.endsWith('.md'), isTrue);
      final base = name.substring(0, name.length - 3);
      expect(base.runes.length, lessThanOrEqualTo(48));
      expect(base.endsWith('_'), isFalse);
    });

    test('falls back cleanly when novel and chapter titles contain only illegal characters', () {
      final illegalBranch = ForkBranch(
        id: 'branch_illegal',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: r'/:*?"<>|',
        title: '',
        originalExcerpt: '',
        turns: const [],
        updatedAt: DateTime(2026, 11, 27, 15, 0),
      );

      final name = StoryExporter.suggestedFileName(
        branch: illegalBranch,
        format: ExportFormat.plainText,
        novelTitle: r'***///',
      );
      expect(name, '平行世界.txt');
    });
  });

  group('StoryForkScreen One-Tap Markdown Copy & Export UI', () {
    testWidgets('copies formatted Markdown to clipboard on one-tap button press', (tester) async {
      String? clipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            clipboardText = args['text'] as String?;
            return null;
          }
          if (call.method == 'Clipboard.getData') {
            return <String, dynamic>{'text': clipboardText};
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();
      await controller.addNovel(
        Novel(
          id: 'novel_md_01',
          title: '青云宗外门',
          author: '墨染青衫',
          chapters: [sampleChapter],
          addedAt: DateTime(2026, 11, 27, 8, 0),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: multiTurnBranch,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Tap top AppBar one-tap Markdown copy icon (immediately accessible without scrolling)
      await tester.tap(find.byTooltip('一键复制 Markdown'));
      await tester.pumpAndSettle();

      expect(clipboardText, isNotNull);
      expect(clipboardText, contains('# 《青云宗外门》平行世界改写'));
      expect(clipboardText, contains('- **原著作者**：墨染青衫'));
      expect(clipboardText, contains('| 苏清婉 | 脸色惨白 | -60 | -25 |'));
      expect(clipboardText, contains('## 第 2 幕：揭穿养魂佩实为残缺魔器'));
      expect(find.textContaining('已一键复制 Markdown'), findsOneWidget);

      // 2. Scroll to bottom inline quick-export bar and verify it also copies Markdown
      clipboardText = null;
      final quickCopyBtn = find.text('一键复制 Markdown');
      await tester.scrollUntilVisible(
        quickCopyBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(quickCopyBtn);
      await tester.pumpAndSettle();

      expect(clipboardText, contains('# 《青云宗外门》平行世界改写'));
      expect(clipboardText, contains('## 第 1 幕：直接掀桌子硬刚，当众退婚'));
    });

    testWidgets('hides quick export bar when branch has no turns yet', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      final emptyBranch = ForkBranch(
        id: 'branch_zero',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '第一章',
        title: '第一章 · 平行世界',
        originalExcerpt: '原著锚点',
        turns: const [],
        updatedAt: DateTime(2026, 11, 27, 10, 0),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: emptyBranch,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('一键复制 Markdown'), findsNothing);
      expect(find.text('一键复制 Markdown'), findsNothing);
      expect(find.text('导出文件'), findsNothing);
    });

    testWidgets('toggles original chapter and per-turn state chips in export sheet', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();
      await controller.addNovel(
        Novel(
          id: 'novel_md_01',
          title: '青云宗外门',
          author: '墨染青衫',
          chapters: [sampleChapter],
          addedAt: DateTime(2026, 11, 27, 8, 0),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.inkNight),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: multiTurnBranch,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final exportBtn = find.text('导出文件');
      await tester.scrollUntilVisible(
        exportBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(exportBtn);
      await tester.pumpAndSettle();

      expect(find.text('附带原章节全文'), findsOneWidget);
      expect(find.text('附带每幕状态演进'), findsOneWidget);

      await tester.tap(find.text('附带原章节全文'));
      await tester.tap(find.text('附带每幕状态演进'));
      await tester.pumpAndSettle();

      final previewWidget = tester.widget<SelectableText>(
        find.byType(SelectableText).last,
      );
      expect(previewWidget.data, contains('## 原著章节原文：第一章 演武场退婚'));
      expect(previewWidget.data, contains('> **本幕角色状态**：主角：炼气四层 · 气势暴涨'));
    });
  });

  group('StoryExporter story card helpers', () {
    bool hasNoLoneSurrogates(String value) {
      final units = value.codeUnits;
      for (var i = 0; i < units.length; i++) {
        final unit = units[i];
        final isHigh = unit >= 0xD800 && unit <= 0xDBFF;
        final isLow = unit >= 0xDC00 && unit <= 0xDFFF;
        if (isHigh) {
          if (i + 1 >= units.length) return false;
          final next = units[i + 1];
          if (next < 0xDC00 || next > 0xDFFF) return false;
          i++;
        } else if (isLow) {
          return false;
        }
      }
      return true;
    }

    test('suggestedCardFileName sanitizes illegal characters and clips long emoji titles safely', () {
      final illegalBranch = ForkBranch(
        id: 'card_illegal',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: r'/:*?"<>|',
        title: '',
        originalExcerpt: '',
        turns: const [],
        updatedAt: DateTime(2026, 11, 27, 15, 0),
      );
      final sanitizedName = StoryExporter.suggestedCardFileName(
        branch: illegalBranch,
        novelTitle: r'***///',
      );
      expect(sanitizedName, '故事卡片.png');

      final longEmojiBranch = ForkBranch(
        id: 'card_long_emoji',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '🔥⚡第一章超长章节标题测试_一二三四五六七八九十_再加很多很多字确保超过四十八字符上限',
        title: '平行世界',
        originalExcerpt: '',
        turns: const [],
        updatedAt: DateTime(2026, 11, 27, 15, 0),
      );
      final longName = StoryExporter.suggestedCardFileName(
        branch: longEmojiBranch,
        novelTitle: '🌟穿书测试小说',
      );
      expect(longName.endsWith('.png'), isTrue);
      final base = longName.substring(0, longName.length - 4);
      expect(base.runes.length, lessThanOrEqualTo(48));
      expect(base.endsWith('_'), isFalse);
      expect(hasNoLoneSurrogates(base), isTrue);
    });

    test('extractCardExcerpt handles empty branches, fallback non-empty turns, long text, and surrogate pairs', () {
      final emptyBranch = ForkBranch(
        id: 'card_empty',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '第一章',
        title: '空分支',
        originalExcerpt: '',
        turns: const [],
        updatedAt: DateTime(2026, 11, 27, 12, 0),
      );
      final emptyExcerpt = StoryExporter.extractCardExcerpt(emptyBranch);
      expect(emptyExcerpt, isNotEmpty);
      expect(emptyExcerpt, contains('平行世界'));

      final trailingBlankBranch = ForkBranch(
        id: 'card_fallback',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '第二章',
        title: '回退测试',
        originalExcerpt: '',
        updatedAt: DateTime(2026, 11, 27, 12, 0),
        turns: [
          ForkTurn(
            userAction: '亮出底牌',
            narrative: '  第一段正文。\r\n\r\n   第二段正文。  ',
            choices: const [],
            createdAt: DateTime(2026, 11, 27, 12, 0),
          ),
          ForkTurn(
            userAction: '空白幕',
            narrative: '   \r\n\t  ',
            choices: const [],
            createdAt: DateTime(2026, 11, 27, 12, 1),
          ),
        ],
      );
      expect(
        StoryExporter.extractCardExcerpt(trailingBlankBranch),
        '第一段正文。\n第二段正文。',
      );

      final emojiText = '${'🔥🌟⚔️' * 30}青云宗演武场风云骤变';
      final longBranch = ForkBranch(
        id: 'card_emoji_long',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '第三章',
        title: '长文截断',
        originalExcerpt: '',
        updatedAt: DateTime(2026, 11, 27, 12, 0),
        turns: [
          ForkTurn(
            userAction: '触发大招',
            narrative: emojiText,
            choices: const [],
            createdAt: DateTime(2026, 11, 27, 12, 0),
          ),
        ],
      );
      final clipped = StoryExporter.extractCardExcerpt(longBranch, maxChars: 25);
      expect(clipped.endsWith('…'), isTrue);
      expect(clipped.runes.length, lessThanOrEqualTo(25));
      expect(hasNoLoneSurrogates(clipped), isTrue);
    });
  });

  group('ExportBranchSheet Story Card UI & PNG Export', () {
    Future<void> openStoryCardSheet(
      WidgetTester tester, {
      required PaperThemeMode theme,
      required ForkBranch branch,
      Size surfaceSize = const Size(390, 844),
    }) async {
      await tester.binding.setSurfaceSize(surfaceSize);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(theme),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showExportBranchSheet(
                    context: context,
                    branch: branch,
                    theme: theme,
                    novelTitle: '青云宗外门',
                    novelAuthor: '墨染青衫',
                    originalChapter: sampleChapter,
                  ),
                  child: const Text('打开导出面板'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('打开导出面板'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('故事卡片'));
      await tester.pumpAndSettle();
    }

    testWidgets('renders story card metadata, action quote, RPG badges, and toggles RPG state live', (tester) async {
      await openStoryCardSheet(
        tester,
        theme: PaperThemeMode.ricePaper,
        branch: multiTurnBranch,
      );

      expect(find.text('《青云宗外门》'), findsOneWidget);
      expect(find.text('掀桌反杀线'), findsOneWidget);
      expect(find.text('第一章 演武场退婚'), findsOneWidget);
      expect(find.text('「揭穿养魂佩实为残缺魔器」'), findsOneWidget);
      expect(
        find.text('林尘指尖弹出一缕灵火，玉佩表面顿时浮现暗红裂纹。'),
        findsOneWidget,
      );
      expect(find.text('炼气四层 · 掌握主动'), findsOneWidget);
      expect(find.textContaining('苏清婉'), findsOneWidget);
      expect(find.textContaining('长老赵玄'), findsOneWidget);
      expect(find.text('StoryFork · 平行世界典藏'), findsOneWidget);
      expect(find.text('保存卡片 PNG'), findsOneWidget);
      expect(find.text('复制卡片文案'), findsOneWidget);

      // Toggle RPG status badges off and verify live preview updates
      await tester.tap(find.text('显示 RPG 局势徽章'));
      await tester.pumpAndSettle();
      expect(find.text('炼气四层 · 掌握主动'), findsNothing);
      expect(find.textContaining('苏清婉'), findsNothing);

      // Toggle RPG status badges back on
      await tester.tap(find.text('显示 RPG 局势徽章'));
      await tester.pumpAndSettle();
      expect(find.text('炼气四层 · 掌握主动'), findsOneWidget);
    });

    testWidgets('renders story card with zero overflow on 390x844 across all 3 paper themes', (tester) async {
      for (final mode in PaperThemeMode.values) {
        await openStoryCardSheet(
          tester,
          theme: mode,
          branch: multiTurnBranch,
          surfaceSize: const Size(390, 844),
        );

        expect(find.byKey(const Key('story_export_card')), findsOneWidget);
        expect(find.text('保存卡片 PNG'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('captures valid PNG bytes with magic header from story card RepaintBoundary', (tester) async {
      await openStoryCardSheet(
        tester,
        theme: PaperThemeMode.parchment,
        branch: multiTurnBranch,
      );

      final boundaryFinder = find.descendant(
        of: find.byKey(const Key('story_export_card')),
        matching: find.byType(RepaintBoundary),
      );
      expect(boundaryFinder, findsOneWidget);

      final boundary = tester.renderObject<RenderRepaintBoundary>(boundaryFinder);
      final pngBytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2.0);
        try {
          final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
          return byteData?.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      });

      expect(pngBytes, isNotNull);
      expect(pngBytes!.length, greaterThan(8));
      expect(pngBytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });
  });
}
