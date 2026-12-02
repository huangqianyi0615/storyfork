import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyfork/core/state/app_controller.dart';
import 'package:storyfork/core/theme/storyfork_theme.dart';
import 'package:storyfork/features/bookshelf/bookshelf_screen.dart';
import 'package:storyfork/features/reader/reader_screen.dart';
import 'package:storyfork/features/story_fork/fate_tree_sheet.dart';
import 'package:storyfork/features/story_fork/story_fork_screen.dart';
import 'package:storyfork/models/story_models.dart';

void main() {
  ForkBranch buildRootBranch({String id = 'branch_root', String novelId = 'novel_tree_01'}) {
    return ForkBranch(
      id: id,
      novelId: novelId,
      chapterIndex: 0,
      chapterTitle: '第一章 演武场退婚风波',
      title: '主线 · 当众撕毁婚书',
      originalExcerpt: '【当前章节】苏清婉冷眼看着演武场上的林尘。',
      updatedAt: DateTime(2026, 11, 29, 1, 0),
      turns: [
        ForkTurn(
          userAction: '直接掀桌子硬刚，当众撕碎退婚书',
          narrative: '林尘抬手震裂青石案，婚书碎成漫天白雪。',
          choices: const ['揭穿玉佩真相', '转身离去'],
          storyState: const StoryState(
            protagonistStatus: '炼气四层 · 锋芒毕露',
            location: '青云宗演武场',
            characters: [
              CharacterStatus(name: '苏清婉', attitude: '惊怒交加', affinity: -35, delta: -25),
            ],
          ),
          createdAt: DateTime(2026, 11, 29, 0, 40),
        ),
        ForkTurn(
          userAction: '指尖灵火引出养魂佩魔气',
          narrative: '暗红裂纹爬满玉佩，四座哗然。',
          choices: const ['索要聚气丹', '拜入赵玄门下'],
          storyState: const StoryState(
            protagonistStatus: '炼气五层 · 掌控全场',
            location: '演武场高台',
            characters: [
              CharacterStatus(name: '长老赵玄', attitude: '暗自赞赏', affinity: 40, delta: 25),
            ],
          ),
          createdAt: DateTime(2026, 11, 29, 0, 50),
        ),
        ForkTurn(
          userAction: '拜入赵玄长老门下，夺走原著机缘',
          narrative: '紫玉传功令落入林尘掌心，从此改天换命。',
          choices: const ['前往藏经阁', '闭关筑基'],
          storyState: const StoryState(
            protagonistStatus: '亲传预备 · 声震外门',
            location: '演武场高台',
            characters: [
              CharacterStatus(name: '长老赵玄', attitude: '器重有加', affinity: 65, delta: 25),
            ],
          ),
          createdAt: DateTime(2026, 11, 29, 1, 0),
        ),
      ],
    );
  }

  group('ForkBranch lineage & legacy serialization compatibility', () {
    test('deserializes legacy JSON without parent fields as root branch', () {
      final legacyJson = <String, dynamic>{
        'id': 'legacy_01',
        'novelId': 'novel_01',
        'chapterIndex': 2,
        'chapterTitle': '第三章 藏经阁暗影',
        'title': '旧存档主线',
        'originalExcerpt': '旧存档原文片段',
        'turns': const <Map<String, dynamic>>[],
        'updatedAt': '2026-11-28T12:00:00.000',
      };

      final parsed = ForkBranch.fromJson(legacyJson);
      expect(parsed.id, 'legacy_01');
      expect(parsed.parentBranchId, isNull);
      expect(parsed.parentTurnIndex, isNull);
      expect(parsed.isRootBranch, isTrue);

      final reEncoded = parsed.toJson();
      expect(reEncoded.containsKey('parentBranchId'), isFalse);
      expect(reEncoded.containsKey('parentTurnIndex'), isFalse);
    });

    test('serializes parent fields and supports copyWith(clearParent: true)', () {
      final root = buildRootBranch();
      final child = root.forkFromTurn(
        1,
        newId: 'branch_child_01',
        customTitle: '子世界 · 索要丹药线',
      );

      expect(child.isRootBranch, isFalse);
      expect(child.parentBranchId, root.id);
      expect(child.parentTurnIndex, 1);
      expect(child.turns.length, 2);
      expect(child.turns.first.userAction, root.turns[0].userAction);
      expect(child.turns.last.userAction, root.turns[1].userAction);

      final roundTrip = ForkBranch.fromJson(child.toJson());
      expect(roundTrip.parentBranchId, root.id);
      expect(roundTrip.parentTurnIndex, 1);
      expect(roundTrip.isRootBranch, isFalse);

      final promoted = roundTrip.copyWith(clearParent: true);
      expect(promoted.parentBranchId, isNull);
      expect(promoted.parentTurnIndex, isNull);
      expect(promoted.isRootBranch, isTrue);
    });
  });

  group('AppController.forkBranchFromTurn & deleteBranch promotion', () {
    test('persists unsaved parent first, creates child branch, and survives reload', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      final unsavedRoot = buildRootBranch();
      expect(controller.branches, isEmpty);

      final child = await controller.forkBranchFromTurn(
        unsavedRoot,
        0,
        customTitle: '第一幕反手离场线',
      );

      expect(controller.branches.length, 2);
      expect(controller.branches.any((b) => b.id == unsavedRoot.id), isTrue);
      expect(child.parentBranchId, unsavedRoot.id);
      expect(child.parentTurnIndex, 0);
      expect(child.turns.length, 1);

      // Verify SharedPreferences persistence
      final reloaded = AppController();
      await reloaded.init();
      expect(reloaded.branches.length, 2);
      final persistedChild = reloaded.branches.firstWhere((b) => b.id == child.id);
      expect(persistedChild.parentBranchId, unsavedRoot.id);
      expect(persistedChild.parentTurnIndex, 0);
      expect(persistedChild.title, '第一幕反手离场线');
    });

    test('promotes direct children smoothly when deleting middle or root branch', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      final root = buildRootBranch();
      final mid = await controller.forkBranchFromTurn(root, 1, customTitle: '中层子世界');
      final leaf = await controller.forkBranchFromTurn(mid, 0, customTitle: '三层孙世界');

      // 1. Delete middle branch -> leaf promoted to root with mid's parentTurnIndex
      await controller.deleteBranch(mid.id);
      expect(controller.branches.any((b) => b.id == mid.id), isFalse);
      final promotedLeaf = controller.branches.firstWhere((b) => b.id == leaf.id);
      expect(promotedLeaf.parentBranchId, root.id);
      expect(promotedLeaf.parentTurnIndex, 1);
      expect(promotedLeaf.isRootBranch, isFalse);

      // 2. Delete root branch -> promotedLeaf becomes a root branch (no orphan)
      await controller.deleteBranch(root.id);
      expect(controller.branches.length, 1);
      final newRoot = controller.branches.first;
      expect(newRoot.id, leaf.id);
      expect(newRoot.parentBranchId, isNull);
      expect(newRoot.parentTurnIndex, isNull);
      expect(newRoot.isRootBranch, isTrue);
    });
  });

  group('AppController.deleteNovel cascade & updateReadingProgress clamping', () {
    test('deleteNovel cascades branch cleanup to SharedPreferences without affecting other novels',
        () async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      final targetNovel = Novel(
        id: 'novel_delete_target',
        title: '待删典藏',
        author: '测试作者',
        chapters: const [
          Chapter(title: '第一章', content: '正文一'),
          Chapter(title: '第二章', content: '正文二'),
        ],
        addedAt: DateTime(2026, 11, 30, 10, 0),
      );
      final keptNovel = Novel(
        id: 'novel_keep_other',
        title: '保留典藏',
        author: '测试作者',
        chapters: const [
          Chapter(title: '第一章', content: '正文一'),
        ],
        addedAt: DateTime(2026, 11, 30, 10, 5),
      );

      await controller.addNovel(targetNovel);
      await controller.addNovel(keptNovel);

      final targetRoot = buildRootBranch(id: 'branch_target_root', novelId: targetNovel.id);
      await controller.forkBranchFromTurn(targetRoot, 0, customTitle: '待删子世界');
      final otherRoot = buildRootBranch(id: 'branch_other_root', novelId: keptNovel.id);
      await controller.saveBranch(otherRoot);

      expect(controller.branchesForNovel(targetNovel.id).length, 2);
      expect(controller.branchesForNovel(keptNovel.id).length, 1);

      await controller.deleteNovel(targetNovel.id);

      expect(controller.novels.any((n) => n.id == targetNovel.id), isFalse);
      expect(controller.branchesForNovel(targetNovel.id), isEmpty);
      expect(controller.branchesForNovel(keptNovel.id).length, 1);
      expect(controller.branchesForNovel(keptNovel.id).first.id, otherRoot.id);

      // Reload from SharedPreferences to verify orphan branches are gone persistently
      final reloaded = AppController();
      await reloaded.init();
      expect(reloaded.novels.any((n) => n.id == targetNovel.id), isFalse);
      expect(reloaded.branchesForNovel(targetNovel.id), isEmpty);
      expect(reloaded.branchesForNovel(keptNovel.id).length, 1);
      expect(reloaded.branchesForNovel(keptNovel.id).first.id, otherRoot.id);
    });

    test('updateReadingProgress clamps negative, overflow, and empty-chapter indices', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      final multiChapterNovel = Novel(
        id: 'novel_clamp_01',
        title: '三章测试',
        author: '测试作者',
        chapters: const [
          Chapter(title: '第一章', content: '一'),
          Chapter(title: '第二章', content: '二'),
          Chapter(title: '第三章', content: '三'),
        ],
        addedAt: DateTime(2026, 11, 30, 10, 0),
      );
      final emptyChapterNovel = Novel(
        id: 'novel_clamp_empty',
        title: '空章测试',
        author: '测试作者',
        chapters: const [],
        addedAt: DateTime(2026, 11, 30, 10, 1),
      );

      await controller.addNovel(multiChapterNovel);
      await controller.addNovel(emptyChapterNovel);

      await controller.updateReadingProgress(multiChapterNovel.id, -5);
      expect(
        controller.novels.firstWhere((n) => n.id == multiChapterNovel.id).currentChapterIndex,
        0,
      );

      await controller.updateReadingProgress(multiChapterNovel.id, 999);
      expect(
        controller.novels.firstWhere((n) => n.id == multiChapterNovel.id).currentChapterIndex,
        2,
      );

      await controller.updateReadingProgress(multiChapterNovel.id, 1);
      expect(
        controller.novels.firstWhere((n) => n.id == multiChapterNovel.id).currentChapterIndex,
        1,
      );

      await controller.updateReadingProgress(emptyChapterNovel.id, 5);
      expect(
        controller.novels.firstWhere((n) => n.id == emptyChapterNovel.id).currentChapterIndex,
        0,
      );
    });
  });

  group('Fate Tree Sheet & StoryForkScreen Integration', () {
    testWidgets('renders Bezier fate tree, switches branch, forks new world, and deletes with confirm',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      final root = buildRootBranch();
      final child = await controller.forkBranchFromTurn(root, 0, customTitle: '隐忍潜伏线');

      ForkBranch? selectedBranch;
      ForkBranch? forkedSource;
      int? forkedTurn;

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showFateTreeSheet(
                    context: context,
                    controller: controller,
                    activeBranch: root,
                    onSelectBranch: (b) => selectedBranch = b,
                    onForkNewWorld: (src, idx) async {
                      forkedSource = src;
                      forkedTurn = idx;
                    },
                  );
                },
                child: const Text('打开图谱'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open sheet
      await tester.tap(find.text('打开图谱'));
      await tester.pumpAndSettle();

      // Verify tree visual elements: InteractiveViewer, CustomPaint, watershed root, active badge, fork badge
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.text('原著分水岭'), findsOneWidget);
      expect(find.text('当前所在'), findsOneWidget);
      expect(find.text('第 1 幕裂变'), findsOneWidget);
      expect(find.text('2 条世界线'), findsOneWidget);
      expect(find.text('隐忍潜伏线'), findsOneWidget);

      // Tap child node to inspect -> then tap '进入此世界' to switch
      await tester.tap(find.text('隐忍潜伏线'));
      await tester.pumpAndSettle();
      expect(find.text('进入此世界'), findsOneWidget);

      await tester.tap(find.text('进入此世界'));
      await tester.pumpAndSettle();
      expect(selectedBranch?.id, child.id);

      // Reopen sheet, choose turn 2 on active root, and trigger fork callback
      await tester.tap(find.text('打开图谱'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('第 2 幕'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('从第 2 幕裂变新平行世界'));
      await tester.pumpAndSettle();
      expect(forkedSource?.id, root.id);
      expect(forkedTurn, 1);

      // Reopen sheet, select child branch, delete with confirmation dialog
      await tester.tap(find.text('打开图谱'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('隐忍潜伏线'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('删除此世界线'));
      await tester.pumpAndSettle();
      expect(find.text('删除平行世界？'), findsOneWidget);

      await tester.tap(find.text('确认删除'));
      await tester.pumpAndSettle();
      expect(controller.branches.length, 1);
      expect(find.text('1 条世界线'), findsOneWidget);
    });

    testWidgets('StoryForkScreen opens Fate Tree from AppBar and forks directly from any turn banner',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();
      final root = buildRootBranch();
      await controller.saveBranch(root);

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.parchment),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: root,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Tap inline '由此分叉' micro-capsule on Turn 1 banner
      final turn1ForkCapsule = find.byTooltip('从第 1 幕分叉开辟新平行世界');
      expect(turn1ForkCapsule, findsOneWidget);
      await tester.tap(turn1ForkCapsule);
      await tester.pumpAndSettle();

      expect(controller.branches.length, 2);
      expect(find.text('平行世界 · 偏离 1 幕'), findsOneWidget);
      expect(find.textContaining('已从第 1 幕开辟新平行世界'), findsOneWidget);

      // 2. Open Fate Tree from AppBar icon and switch back to the 3-turn root world
      final mapBtn = find.byTooltip('平行世界命运图谱');
      expect(mapBtn, findsOneWidget);
      await tester.tap(mapBtn);
      await tester.pumpAndSettle();

      expect(find.text('2 条世界线'), findsOneWidget);
      await tester.tap(find.text('主线 · 当众撕毁婚书'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('进入此世界'));
      await tester.pumpAndSettle();

      expect(find.text('平行世界 · 偏离 3 幕'), findsOneWidget);
      expect(find.textContaining('已切换至平行世界'), findsOneWidget);
    });

    testWidgets('renders Fate Tree & StoryForkScreen on 390x844 narrow iPhone across all 3 themes without overflow',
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
            apiKey: 'sk-narrow-test',
            model: 'deepseek-reasoner-ultra-long-model-id',
          ),
        );

        final root = ForkBranch(
          id: 'root_${mode.name}',
          novelId: 'novel_narrow_${mode.name}',
          chapterIndex: 0,
          chapterTitle: '第八十八章 超长章节名称在三百九十像素窄屏下的命运图谱布局压测',
          title: '主干 · 超长世界标题压力测试线',
          originalExcerpt: '原著切入锚点',
          updatedAt: DateTime(2026, 11, 29, 1, 0),
          turns: [
            ForkTurn(
              userAction: '超长行动文案测试三百九十像素窄屏下右侧由此分叉胶囊绝不横向溢出',
              narrative: '第一幕测试正文内容。',
              choices: const ['硬刚到底', '智取破局', '另辟蹊径'],
              storyState: const StoryState(
                protagonistStatus: '金丹初期 · 剑意冲霄',
                location: '青云宗演武场',
                characters: [
                  CharacterStatus(name: '苏清婉', attitude: '震惊', affinity: -40, delta: -20),
                  CharacterStatus(name: '长老赵玄', attitude: '赏识', affinity: 45, delta: 20),
                ],
              ),
              createdAt: DateTime(2026, 11, 29, 0, 50),
            ),
            ForkTurn(
              userAction: '第二幕决战',
              narrative: '第二幕测试正文内容。',
              choices: const ['乘胜追击'],
              storyState: const StoryState(
                protagonistStatus: '金丹中期 · 威震八方',
                characters: [
                  CharacterStatus(name: '长老赵玄', attitude: '倾囊相授', affinity: 70, delta: 25),
                ],
              ),
              createdAt: DateTime(2026, 11, 29, 1, 0),
            ),
          ],
        );

        final childA = await controller.forkBranchFromTurn(
          root,
          0,
          customTitle: '支线甲 · 暗渡陈仓夺残玉',
        );
        await controller.forkBranchFromTurn(
          root,
          1,
          customTitle: '支线乙 · 拜师长老掀翻苏家',
        );
        await controller.forkBranchFromTurn(
          childA,
          0,
          customTitle: '孙线丙 · 连夜远遁百里外',
        );

        // Push StoryForkScreen on top of a root route so AppBar ALSO includes the leading back button!
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(mode),
            theme: StoryForkTheme.build(mode),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => StoryForkScreen(
                            controller: controller,
                            initialBranch: root,
                          ),
                        ),
                      );
                    },
                    child: const Text('进入穿书'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('进入穿书'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Screen overflow in ${mode.name}');

        // Open Fate Tree Sheet in narrow viewport
        await tester.tap(find.byTooltip('平行世界命运图谱'));
        await tester.pumpAndSettle();
        expect(find.text('平行世界命运图谱'), findsOneWidget);
        expect(find.text('4 条世界线'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Fate Tree sheet overflow in ${mode.name}');

        // Close sheet cleanly before next theme iteration
        Navigator.of(tester.element(find.text('平行世界命运图谱'))).pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets(
      'renames active and non-active branches, blocks blank input, respects cancel, persists to SharedPreferences, and syncs StoryForkScreen AppBar',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();
        final root = buildRootBranch();
        await controller.saveBranch(root);

        await tester.pumpWidget(
          MaterialApp(
            theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
            home: StoryForkScreen(
              controller: controller,
              initialBranch: root,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // AppBar prioritizes branch.title over chapterTitle
        expect(find.text('主线 · 当众撕毁婚书'), findsOneWidget);

        // Open Fate Tree when only 1 branch exists: rename is still available while delete is hidden
        await tester.tap(find.byTooltip('平行世界命运图谱'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('删除此世界线'), findsNothing);
        expect(find.byTooltip('重命名世界线'), findsOneWidget);

        // 1. Blank input is blocked with validation error
        await tester.tap(find.byTooltip('重命名世界线'));
        await tester.pumpAndSettle();
        expect(find.text('重命名平行世界'), findsOneWidget);

        final dialogField = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        expect(tester.widget<TextField>(dialogField).controller?.text, '主线 · 当众撕毁婚书');

        await tester.enterText(dialogField, '   ');
        await tester.pumpAndSettle();
        expect(find.text('世界线名称不能为空'), findsOneWidget);

        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
        // Dialog stays open because save is blocked
        expect(find.text('重命名平行世界'), findsOneWidget);

        // 2. Cancel does not modify branch title
        await tester.enterText(dialogField, '不会保存的标题');
        await tester.pumpAndSettle();
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(find.text('重命名平行世界'), findsNothing);
        expect(
          controller.branches.firstWhere((b) => b.id == root.id).title,
          '主线 · 当众撕毁婚书',
        );

        // 3. Rename active branch with trimmed input -> updates Fate Tree, AppBar, SnackBar & persists
        await tester.tap(find.byTooltip('重命名世界线'));
        await tester.pumpAndSettle();
        await tester.enterText(dialogField, '  霸道剑尊线  ');
        await tester.pumpAndSettle();
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();

        expect(find.text('重命名平行世界'), findsNothing);
        expect(
          controller.branches.firstWhere((b) => b.id == root.id).title,
          '霸道剑尊线',
        );
        expect(find.text('霸道剑尊线'), findsWidgets);

        // Close Fate Tree -> StoryForkScreen AppBar & SnackBar reflect renamed active branch
        Navigator.of(tester.element(find.text('平行世界命运图谱'))).pop();
        await tester.pumpAndSettle();
        expect(find.text('霸道剑尊线'), findsOneWidget);
        expect(find.text('已重命名为「霸道剑尊线」'), findsOneWidget);

        // 4. Create a second (non-active) branch and rename it without changing active AppBar title
        final updatedRoot = controller.branches.firstWhere((b) => b.id == root.id);
        final child = await controller.forkBranchFromTurn(
          updatedRoot,
          0,
          customTitle: '隐忍潜伏线',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('平行世界命运图谱'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('隐忍潜伏线'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('重命名世界线'));
        await tester.pumpAndSettle();
        await tester.enterText(dialogField, '暗影潜行线');
        await tester.pumpAndSettle();
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();

        expect(
          controller.branches.firstWhere((b) => b.id == child.id).title,
          '暗影潜行线',
        );
        expect(find.text('暗影潜行线'), findsWidgets);

        Navigator.of(tester.element(find.text('平行世界命运图谱'))).pop();
        await tester.pumpAndSettle();
        // Active StoryForkScreen title remains the active branch's title
        expect(find.text('霸道剑尊线'), findsOneWidget);

        // 5. Verify persistence in SharedPreferences across reload
        final reloaded = AppController();
        await reloaded.init();
        expect(reloaded.branches.firstWhere((b) => b.id == root.id).title, '霸道剑尊线');
        expect(reloaded.branches.firstWhere((b) => b.id == child.id).title, '暗影潜行线');
      },
    );

    testWidgets(
      'StoryForkScreen AppBar falls back to chapterTitle when branch title is blank',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();
        final blankTitleBranch = buildRootBranch().copyWith(title: '   ');
        await controller.saveBranch(blankTitleBranch);

        await tester.pumpWidget(
          MaterialApp(
            theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
            home: StoryForkScreen(
              controller: controller,
              initialBranch: blankTitleBranch,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('第一章 演武场退婚风波'), findsOneWidget);
      },
    );

    testWidgets(
      'renders rename dialog and updated AppBar on 390x844 across all 3 themes without overflow',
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
              apiKey: 'sk-rename-narrow',
              model: 'deepseek-reasoner-ultra-long-model-id',
            ),
          );

          final root = buildRootBranch(
            id: 'rename_narrow_${mode.name}',
            novelId: 'novel_rename_${mode.name}',
          );
          await controller.saveBranch(root);
          await controller.forkBranchFromTurn(root, 0, customTitle: '支线甲 · 暗渡陈仓');

          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey('rename_${mode.name}'),
              theme: StoryForkTheme.build(mode),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => StoryForkScreen(
                              controller: controller,
                              initialBranch: root,
                            ),
                          ),
                        );
                      },
                      child: const Text('进入推演'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('进入推演'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Initial AppBar overflow in ${mode.name}');

          await tester.tap(find.byTooltip('平行世界命运图谱'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('重命名世界线'));
          await tester.pumpAndSettle();
          expect(find.text('重命名平行世界'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'Rename dialog overflow in ${mode.name}');

          const longRenamedTitle = '超长自定义平行世界线名称在三百九十像素窄屏顶栏下的极端防溢出回归测试标题';
          final dialogField = find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          );
          await tester.enterText(dialogField, longRenamedTitle);
          await tester.pumpAndSettle();
          await tester.tap(find.text('保存'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Post-rename sheet overflow in ${mode.name}');

          Navigator.of(tester.element(find.text('平行世界命运图谱'))).pop();
          await tester.pumpAndSettle();
          expect(find.text(longRenamedTitle), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Updated AppBar overflow in ${mode.name}',
          );
        }
      },
    );
  });

  group('Bookshelf Fate Desk Spotlight & Quick Resume', () {
    testWidgets(
      'prioritizes latest updatedAt branch novel on desk card, resumes StoryForkScreen directly, and opens ReaderScreen via 读原著',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();

        final olderNovel = controller.novels[0];
        final newerNovel = controller.novels[1];

        final olderBranch = buildRootBranch(
          id: 'branch_older',
          novelId: olderNovel.id,
        ).copyWith(
          title: '较早推演线',
          updatedAt: DateTime(2026, 12, 1, 8, 0),
        );
        final latestBranch = buildRootBranch(
          id: 'branch_latest',
          novelId: newerNovel.id,
        ).copyWith(
          title: '最新平行世界 · 逆转终局',
          updatedAt: DateTime(2026, 12, 1, 12, 30),
        );
        final orphanBranch = buildRootBranch(
          id: 'branch_orphan',
          novelId: 'deleted_novel_id',
        ).copyWith(
          title: '孤立分支不应被选中',
          updatedAt: DateTime(2026, 12, 1, 23, 59),
        );

        await controller.saveBranch(olderBranch);
        await controller.saveBranch(latestBranch);
        await controller.saveBranch(orphanBranch);

        await tester.pumpWidget(
          MaterialApp(
            theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
            home: BookshelfScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        // Desk card shows latest valid branch title, turn count, and action buttons
        expect(find.text('最新平行世界 · 逆转终局'), findsOneWidget);
        expect(find.textContaining('已推演 3 幕'), findsOneWidget);
        expect(find.text('孤立分支不应被选中'), findsNothing);
        expect(find.text('续推世界'), findsOneWidget);
        expect(find.text('读原著'), findsOneWidget);

        // Tap '续推世界' -> directly opens StoryForkScreen with that branch
        await tester.tap(find.text('续推世界'));
        await tester.pumpAndSettle();
        expect(find.byType(StoryForkScreen), findsOneWidget);
        expect(find.text('最新平行世界 · 逆转终局'), findsOneWidget);

        // Pop back to bookshelf and tap '读原著' -> opens ReaderScreen
        Navigator.of(tester.element(find.byType(StoryForkScreen))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(BookshelfScreen), findsOneWidget);

        await tester.tap(find.text('读原著'));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderScreen), findsOneWidget);
      },
    );

    testWidgets(
      'keeps original 继续展卷 behavior when no valid branches exist',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();

        await tester.pumpWidget(
          MaterialApp(
            theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
            home: BookshelfScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('继续展卷'), findsOneWidget);
        expect(find.text('续推世界'), findsNothing);

        await tester.tap(find.text('继续展卷'));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderScreen), findsOneWidget);
      },
    );

    testWidgets(
      'renders BookshelfScreen desk card with long titles on 390x844 across all 3 themes without overflow',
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

          final longNovel = Novel(
            id: 'novel_long_${mode.name}',
            title: '超长书名压力测试卷在三百九十像素窄屏案头卡中绝不溢出',
            author: '测试作者',
            chapters: const [
              Chapter(title: '第一章 超长章节标题测试', content: '正文内容。'),
            ],
            addedAt: DateTime(2026, 12, 1, 9, 0),
          );
          await controller.addNovel(longNovel);

          final longBranch = buildRootBranch(
            id: 'branch_long_${mode.name}',
            novelId: longNovel.id,
          ).copyWith(
            title: '超长平行世界分支名称在三百九十像素窄屏案头卡展示与续推按钮零溢出回归测试',
            updatedAt: DateTime(2026, 12, 1, 15, 0),
          );
          await controller.saveBranch(longBranch);

          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey('bookshelf_desk_${mode.name}'),
              theme: StoryForkTheme.build(mode),
              home: BookshelfScreen(controller: controller),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('续推世界'), findsOneWidget);
          expect(find.text('读原著'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Bookshelf desk card overflow in ${mode.name}',
          );
        }
      },
    );
  });
}
