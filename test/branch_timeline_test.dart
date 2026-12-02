import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyfork/core/state/app_controller.dart';
import 'package:storyfork/core/theme/storyfork_theme.dart';
import 'package:storyfork/features/story_fork/branch_timeline_sheet.dart';
import 'package:storyfork/features/story_fork/story_fork_screen.dart';
import 'package:storyfork/models/story_models.dart';

void main() {
  ForkBranch buildSampleThreeTurnBranch() {
    return ForkBranch(
      id: 'branch_timeline_01',
      novelId: 'novel_01',
      chapterIndex: 0,
      chapterTitle: '第一章 演武场退婚风波',
      title: '掀桌反杀线',
      originalExcerpt: '【当前章节】苏清婉冷眼看着演武场上的林尘。',
      updatedAt: DateTime(2026, 11, 27, 19, 0),
      turns: [
        ForkTurn(
          userAction: '直接掀桌子硬刚，当众撕碎退婚书',
          narrative:
              '林尘冷笑一声，抬手便将青石长案震出裂纹，顺势把那纸所谓退婚书扯作漫天飞雪，惊得台下百余名外门弟子齐齐倒吸凉气，连高台上的执法长老都微微眯起了双眼。\n\n第二段正文不应出现在首段摘要中。',
          choices: const ['追问玉佩真相', '转身离开演武场'],
          storyState: const StoryState(
            protagonistStatus: '炼气四层 · 气势暴涨',
            location: '青云宗演武场',
            characters: [
              CharacterStatus(name: '苏清婉', attitude: '惊怒交加', affinity: -35, delta: -25),
              CharacterStatus(name: '长老赵玄', attitude: '暗自赞赏', affinity: 20, delta: 15),
              CharacterStatus(name: '杂役小舟', attitude: '围观吃瓜', affinity: 5, delta: 0),
            ],
          ),
          createdAt: DateTime(2026, 11, 27, 18, 50),
        ),
        ForkTurn(
          userAction: '不动声色揭穿养魂佩实为残缺魔器',
          narrative: '林尘指尖弹出一缕淡金灵火，玉佩表面顿时浮现暗红裂纹，阴寒魔气四散溢出。',
          choices: const ['顺势索要三品聚气丹', '请长老彻查苏家'],
          storyState: const StoryState(
            protagonistStatus: '炼气四层 · 掌握主动',
            location: '演武场高台',
            characters: [
              CharacterStatus(name: '苏清婉', attitude: '脸色惨白', affinity: -60, delta: -25),
            ],
          ),
          createdAt: DateTime(2026, 11, 27, 18, 55),
        ),
        ForkTurn(
          userAction: '当众拜入赵玄长老门下，抢走原著机缘',
          narrative: '赵玄抚须大笑，当场掷下一枚紫玉传功令，满座顿时鸦雀无声。',
          choices: const ['前往藏经阁挑功法', '先回住处闭关突破'],
          storyState: const StoryState(
            protagonistStatus: '亲传预备 · 声名大噪',
            location: '演武场高台',
            characters: [
              CharacterStatus(name: '长老赵玄', attitude: '器重有加', affinity: 55, delta: 35),
            ],
          ),
          createdAt: DateTime(2026, 11, 27, 19, 0),
        ),
      ],
    );
  }

  group('extractTurnSummary', () {
    test('extracts first non-empty paragraph and clips around 60 runes safely', () {
      const longParagraph =
          '🔥林尘冷笑一声，抬手便将青石长案震出裂纹，顺势把那纸所谓退婚书扯作漫天飞雪，惊得台下百余名外门弟子齐齐倒吸凉气，连高台上的执法长老都微微眯起了双眼。\r\n\r\n这是第二段文字。';
      final summary = extractTurnSummary(longParagraph);

      expect(summary.endsWith('…'), isTrue);
      // 60 runes + 1 ellipsis rune
      expect(summary.runes.length, 61);
      expect(summary, isNot(contains('这是第二段文字')));
      expect(summary, startsWith('🔥林尘冷笑一声'));
    });

    test('returns fallback text for blank narrative', () {
      expect(extractTurnSummary('   \r\n  '), '（本幕暂无正文）');
    });
  });

  group('Branch Timeline & Rewind Flow', () {
    testWidgets('hides timeline AppBar button when branch has no turns', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      final emptyBranch = ForkBranch(
        id: 'branch_empty',
        novelId: 'novel_01',
        chapterIndex: 0,
        chapterTitle: '第一章 演武场退婚风波',
        title: '空分支',
        originalExcerpt: '原著锚点',
        turns: const [],
        updatedAt: DateTime(2026, 11, 27, 18, 0),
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

      expect(find.byTooltip('剧情时间线与回溯'), findsNothing);
      expect(find.byIcon(Icons.timeline_rounded), findsNothing);
    });

    testWidgets('renders all turns, summaries, affinity chips, latest badge, and cancels rewind cleanly',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();
      final branch = buildSampleThreeTurnBranch();
      await controller.saveBranch(branch);

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: branch,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open timeline bottom sheet from AppBar
      final timelineBtn = find.byTooltip('剧情时间线与回溯');
      expect(timelineBtn, findsOneWidget);
      await tester.tap(timelineBtn);
      await tester.pumpAndSettle();

      // Header & Turn 1 details
      expect(find.text('剧情时间线与回溯'), findsOneWidget);
      expect(find.text('共 3 幕'), findsOneWidget);
      expect(find.text('第 1 幕'), findsOneWidget);
      expect(find.text('直接掀桌子硬刚，当众撕碎退婚书'), findsWidgets);
      expect(find.text(extractTurnSummary(branch.turns[0].narrative)), findsOneWidget);
      expect(find.text('苏清婉'), findsWidgets);
      expect(find.text('-25'), findsWidgets);
      expect(find.text('长老赵玄'), findsWidgets);
      expect(find.text('+15'), findsOneWidget);
      // Character with delta == 0 is omitted from affinity delta tags
      expect(find.text('杂役小舟'), findsNothing);

      // Scroll inside sheet to reveal Turn 3 and verify latest badge
      final sheetScrollable = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('第 3 幕'),
        200,
        scrollable: sheetScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('当前最新'), findsOneWidget);

      // Scroll back to Turn 1 and trigger rewind confirmation
      await tester.scrollUntilVisible(
        find.text('第 1 幕'),
        -200,
        scrollable: sheetScrollable,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('回溯到此幕').first);
      await tester.pumpAndSettle();

      // Verify confirmation dialog mentions truncating 2 subsequent turns
      expect(find.text('回溯至第 1 幕？'), findsOneWidget);
      expect(find.textContaining('截断之后的 2 幕'), findsOneWidget);

      // Cancel -> branch remains unchanged
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(find.text('剧情时间线与回溯'), findsOneWidget);
      expect(controller.branches.first.turns.length, 3);
    });

    testWidgets('confirms rewind, truncates branch to target turn, shows SnackBar, and persists',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();
      final branch = buildSampleThreeTurnBranch();
      await controller.saveBranch(branch);

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.parchment),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: branch,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open timeline sheet and rewind to Turn 1 (index 0)
      await tester.tap(find.byTooltip('剧情时间线与回溯'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('回溯到此幕').first);
      await tester.pumpAndSettle();
      expect(find.text('回溯至第 1 幕？'), findsOneWidget);

      await tester.tap(find.text('确认回溯'));
      await tester.pumpAndSettle();

      // SnackBar & updated screen state
      expect(find.text('已回溯至第 1 幕'), findsOneWidget);
      expect(find.text('平行世界 · 偏离 1 幕'), findsOneWidget);
      expect(find.textContaining('抬手便将青石长案震出裂纹'), findsOneWidget);
      expect(find.textContaining('紫玉传功令'), findsNothing);

      // Verify in-memory controller & SharedPreferences persistence
      expect(controller.branches.length, 1);
      expect(controller.branches.first.turns.length, 1);
      expect(controller.branches.first.turns.first.userAction, '直接掀桌子硬刚，当众撕碎退婚书');

      final reloadedController = AppController();
      await reloadedController.init();
      expect(reloadedController.branches.length, 1);
      expect(reloadedController.branches.first.turns.length, 1);
      expect(reloadedController.branches.first.turns.first.userAction, '直接掀桌子硬刚，当众撕碎退婚书');
    });

    testWidgets('renders cleanly on 390x844 narrow iPhone across paper themes without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final mode in PaperThemeMode.values) {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();
        await controller.setPaperTheme(mode);
        await controller.saveApiConfig(
          const ApiConfig(
            baseUrl: 'https://example.com/v1',
            apiKey: 'sk-test-narrow',
            model: 'gemini-3.8-pro-ultra-long-model-name-preview',
          ),
        );

        final narrowBranch = ForkBranch(
          id: 'branch_narrow_${mode.name}',
          novelId: 'novel_narrow',
          chapterIndex: 0,
          chapterTitle: '第九十九章 超长章节标题在窄屏三百九十像素下的极端布局压力测试',
          title: '窄屏压测分支',
          originalExcerpt: '原著锚点文本',
          updatedAt: DateTime(2026, 11, 27, 19, 10),
          turns: [
            ForkTurn(
              userAction: '超长用户自由行动描述用于验证三百九十像素窄屏下时间线卡片不会发生横向溢出异常',
              narrative: '第一幕超长正文内容，用于验证首段截断摘要与窄屏换行排版是否完全稳定无溢出。',
              choices: const ['继续硬刚', '冷静观察'],
              storyState: const StoryState(
                protagonistStatus: '炼气大圆满',
                characters: [
                  CharacterStatus(
                    name: '青云宗外门执法大长老赵玄机',
                    attitude: '惊疑不定',
                    affinity: -40,
                    delta: -30,
                  ),
                  CharacterStatus(
                    name: '藏经阁扫地神秘老者',
                    attitude: '暗中相助',
                    affinity: 50,
                    delta: 25,
                  ),
                ],
              ),
              createdAt: DateTime(2026, 11, 27, 19, 5),
            ),
            ForkTurn(
              userAction: '第二幕最新抉择',
              narrative: '第二幕最新正文内容。',
              choices: const ['收尾'],
              storyState: const StoryState(
                protagonistStatus: '筑基初期',
                characters: [
                  CharacterStatus(name: '苏清婉', attitude: '悔恨交加', affinity: 10, delta: 20),
                ],
              ),
              createdAt: DateTime(2026, 11, 27, 19, 10),
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: StoryForkTheme.build(mode),
            home: StoryForkScreen(
              controller: controller,
              initialBranch: narrowBranch,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Screen overflow in ${mode.name}');

        await tester.tap(find.byTooltip('剧情时间线与回溯'));
        await tester.pumpAndSettle();
        expect(find.text('剧情时间线与回溯'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Sheet overflow in ${mode.name}');

        await tester.tap(find.text('回溯到此幕').first);
        await tester.pumpAndSettle();
        expect(find.text('回溯至第 1 幕？'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Dialog overflow in ${mode.name}');

        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.text('剧情时间线与回溯'))).pop();
        await tester.pumpAndSettle();
      }
    });
  });
}
