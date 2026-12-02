import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyfork/core/state/app_controller.dart';
import 'package:storyfork/core/theme/storyfork_theme.dart';
import 'package:storyfork/features/reader/reader_paginator.dart';
import 'package:storyfork/features/reader/reader_screen.dart';
import 'package:storyfork/models/story_models.dart';
import 'package:storyfork/services/sample_novel.dart';

String _stripNewlines(String input) => input.replaceAll('\n', '');

void main() {
  group('ReaderPaginator', () {
    setUp(() {
      ReaderPaginator.clearCache();
    });

    final sampleChapter = SampleNovelFactory.createDefaultSample().chapters.first;
    final longSampleContent = '${sampleChapter.content}\n\n${sampleChapter.content}';

    test('paginates losslessly across font sizes 14 / 18 / 24 and serif / sans styles', () {
      const pageSize = Size(342, 620);
      final expectedCompact = _stripNewlines(ReaderPaginator.normalizeContent(longSampleContent));

      final pageCountsBySize = <double, int>{};

      for (final useSerif in [true, false]) {
        for (final fontSize in [14.0, 18.0, 24.0]) {
          final bodyStyle = StoryTypography.readingBody(
            size: fontSize,
            color: PaperThemeMode.ricePaper.inkPrimary,
            useSerif: useSerif,
          );
          final titleStyle = StoryTypography.serifTitle(
            size: fontSize + 3,
            weight: FontWeight.w800,
            color: PaperThemeMode.ricePaper.inkPrimary,
          );

          final pages = ReaderPaginator.paginate(
            chapterTitle: sampleChapter.title,
            content: longSampleContent,
            pageSize: pageSize,
            bodyStyle: bodyStyle,
            titleStyle: titleStyle,
            chapterIndex: 0,
            useSerif: useSerif,
          );

          expect(pages, isNotEmpty);
          expect(pages.first.isFirstPage, isTrue);
          expect(pages.last.isLastPage, isTrue);

          for (var i = 0; i < pages.length; i++) {
            final page = pages[i];
            expect(page.pageIndex, i);
            expect(page.totalPages, pages.length);
            expect(page.isFirstPage, i == 0);
            expect(page.isLastPage, i == pages.length - 1);
            expect(page.text.trim(), isNotEmpty);
          }

          // Every character and full-width paragraph indent must survive concatenation.
          final joinedCompact = _stripNewlines(pages.map((p) => p.text).join());
          expect(joinedCompact, expectedCompact);

          if (useSerif) {
            pageCountsBySize[fontSize] = pages.length;
          }
        }
      }

      expect(pageCountsBySize[18.0]!, greaterThanOrEqualTo(pageCountsBySize[14.0]!));
      expect(pageCountsBySize[24.0]!, greaterThan(pageCountsBySize[14.0]!));
    });

    test('handles empty, whitespace-only, and degenerate tiny viewports without crashing or looping', () {
      final bodyStyle = StoryTypography.readingBody(
        size: 18,
        color: PaperThemeMode.ricePaper.inkPrimary,
        useSerif: true,
      );
      final titleStyle = StoryTypography.serifTitle(
        size: 21,
        weight: FontWeight.w800,
        color: PaperThemeMode.ricePaper.inkPrimary,
      );

      for (final blank in ['', '   \n\n\t  ']) {
        final pages = ReaderPaginator.paginate(
          chapterTitle: '空白章节',
          content: blank,
          pageSize: const Size(342, 620),
          bodyStyle: bodyStyle,
          titleStyle: titleStyle,
        );
        expect(pages.length, 1);
        expect(pages.first.pageIndex, 0);
        expect(pages.first.totalPages, 1);
        expect(pages.first.text, isEmpty);
        expect(pages.first.isFirstPage, isTrue);
        expect(pages.first.isLastPage, isTrue);
      }

      // Zero-size viewport falls back safely to a single intact page.
      final zeroPages = ReaderPaginator.paginate(
        chapterTitle: '极小视口',
        content: '秋雨刚停，演武场青石板泛着冷光。',
        pageSize: Size.zero,
        bodyStyle: bodyStyle,
        titleStyle: titleStyle,
      );
      expect(zeroPages.length, 1);
      expect(zeroPages.first.text, contains('秋雨刚停'));

      // Extremely narrow/short positive viewport terminates cleanly and preserves all text.
      const tinyText = '青云宗外门演武场上，少年紧握袖中暗绿残玉。';
      final tinyPages = ReaderPaginator.paginate(
        chapterTitle: '狭小视口',
        content: tinyText,
        pageSize: const Size(30, 38),
        bodyStyle: bodyStyle,
        titleStyle: titleStyle,
      );
      expect(tinyPages.length, greaterThan(1));
      expect(
        _stripNewlines(tinyPages.map((p) => p.text).join()),
        _stripNewlines(ReaderPaginator.normalizeContent(tinyText)),
      );
    });

    test('paginates ultra-long single paragraph with surrogate pairs losslessly', () {
      final singleParagraph = List.generate(
        80,
        (i) => '林尘步入演武场第$i息，袖中残玉骤然滚烫🔥仿佛在回应远古剑鸣✨。',
      ).join();

      final bodyStyle = StoryTypography.readingBody(
        size: 18,
        color: PaperThemeMode.inkNight.inkPrimary,
        useSerif: false,
      );
      final titleStyle = StoryTypography.serifTitle(
        size: 21,
        weight: FontWeight.w800,
        color: PaperThemeMode.inkNight.inkPrimary,
      );

      final pages = ReaderPaginator.paginate(
        chapterTitle: '超长单段压力测试',
        content: singleParagraph,
        pageSize: const Size(342, 560),
        bodyStyle: bodyStyle,
        titleStyle: titleStyle,
        chapterIndex: 7,
        useSerif: false,
      );

      expect(pages.length, greaterThan(2));
      expect(pages.first.text.startsWith(ReaderPaginator.paragraphIndent), isTrue);

      // Verify no broken UTF-16 surrogate halves on any page boundary.
      for (final page in pages) {
        final units = page.text.codeUnits;
        for (var i = 0; i < units.length; i++) {
          final cu = units[i];
          if (cu >= 0xD800 && cu <= 0xDBFF) {
            expect(i + 1 < units.length, isTrue);
            expect(units[i + 1] >= 0xDC00 && units[i + 1] <= 0xDFFF, isTrue);
            i++;
          } else {
            expect(cu >= 0xDC00 && cu <= 0xDFFF, isFalse);
          }
        }
      }

      final joinedCompact = _stripNewlines(pages.map((p) => p.text).join());
      expect(joinedCompact, _stripNewlines(ReaderPaginator.normalizeContent(singleParagraph)));
    });

    test('caches identical (chapterIndex, pageSize, fontSize, useSerif) results in memory', () {
      final bodyStyle = StoryTypography.readingBody(
        size: 18,
        color: PaperThemeMode.ricePaper.inkPrimary,
        useSerif: true,
      );
      final titleStyle = StoryTypography.serifTitle(
        size: 21,
        weight: FontWeight.w800,
        color: PaperThemeMode.ricePaper.inkPrimary,
      );

      final first = ReaderPaginator.paginate(
        chapterTitle: sampleChapter.title,
        content: sampleChapter.content,
        pageSize: const Size(342, 620),
        bodyStyle: bodyStyle,
        titleStyle: titleStyle,
        chapterIndex: 0,
        useSerif: true,
      );
      expect(ReaderPaginator.cacheSize, 1);

      final second = ReaderPaginator.paginate(
        chapterTitle: sampleChapter.title,
        content: sampleChapter.content,
        pageSize: const Size(342, 620),
        bodyStyle: bodyStyle,
        titleStyle: titleStyle,
        chapterIndex: 0,
        useSerif: true,
      );
      expect(identical(first, second), isTrue);
      expect(ReaderPaginator.cacheSize, 1);

      // Changing useSerif or fontSize creates a distinct cache entry.
      final sans = ReaderPaginator.paginate(
        chapterTitle: sampleChapter.title,
        content: sampleChapter.content,
        pageSize: const Size(342, 620),
        bodyStyle: StoryTypography.readingBody(
          size: 18,
          color: PaperThemeMode.ricePaper.inkPrimary,
          useSerif: false,
        ),
        titleStyle: titleStyle,
        chapterIndex: 0,
        useSerif: false,
      );
      expect(identical(first, sans), isFalse);
      expect(ReaderPaginator.cacheSize, 2);
    });
  });

  group('ReaderScreen Dual-Mode & 390x844 Narrow Viewport', () {
    Future<AppController> pumpReader(
      WidgetTester tester, {
      Map<String, Object> initialPrefs = const {},
      PaperThemeMode theme = PaperThemeMode.ricePaper,
    }) async {
      SharedPreferences.setMockInitialValues(initialPrefs);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = AppController();
      await controller.init();
      await controller.setPaperTheme(theme);
      addTearDown(controller.dispose);

      final novelId = controller.novels.first.id;
      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(theme),
          home: ReaderScreen(
            controller: controller,
            novelId: novelId,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('supports horizontal swipe, left/right 26% edge tap, cross-chapter navigation, and center tap chrome toggle', (tester) async {
      await pumpReader(tester);

      // Starts in paged mode on page 1 of Chapter 1 with chrome visible.
      expect(find.byType(PageView), findsOneWidget);
      expect(find.text('翻页'), findsOneWidget);
      expect(find.text('宋体'), findsOneWidget);
      expect(find.text('穿书介入'), findsOneWidget);
      final pageOneFooterFinder = find.textContaining(RegExp(r'第 1 / \d+ 页'));
      expect(pageOneFooterFinder, findsOneWidget);
      expect(tester.takeException(), isNull);

      // Extract total pages of Chapter 1 from footer label.
      final footerWidget = tester.widget<Text>(pageOneFooterFinder);
      final match = RegExp(r'第 1 / (\d+) 页').firstMatch(footerWidget.data ?? '');
      expect(match, isNotNull);
      final ch1TotalPages = int.parse(match!.group(1)!);
      expect(ch1TotalPages, greaterThanOrEqualTo(2));

      // 1. Horizontal swipe left advances from page 1 -> page 2.
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.textContaining('第 2 / $ch1TotalPages 页'), findsOneWidget);

      // 2. Tap left 26% zone (dx=30/390 = 7.7%) flips back to page 1.
      await tester.tapAt(const Offset(30, 400));
      await tester.pumpAndSettle();
      expect(find.textContaining('第 1 / $ch1TotalPages 页'), findsOneWidget);

      // 3. Tap right 26% zone (dx=360/390 = 92.3%) to walk to last page of Chapter 1.
      for (var step = 1; step < ch1TotalPages; step++) {
        await tester.tapAt(const Offset(360, 400));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('第 $ch1TotalPages / $ch1TotalPages 页'), findsOneWidget);
      expect(find.text('上一章'), findsOneWidget);
      expect(find.text('下一章'), findsOneWidget);
      expect(find.textContaining('穿书介入'), findsAtLeastNWidgets(1));

      // 4. Tap right 26% zone on last page crosses into Chapter 2, page 1.
      await tester.tapAt(const Offset(360, 400));
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'第 1 / \d+ 页')), findsOneWidget);
      expect(find.textContaining('第二章'), findsAtLeastNWidgets(1));

      // 5. Tap left 26% zone on Chapter 2 page 1 jumps back to Chapter 1's LAST page.
      await tester.tapAt(const Offset(30, 400));
      await tester.pumpAndSettle();
      expect(find.textContaining('第 $ch1TotalPages / $ch1TotalPages 页'), findsOneWidget);
      expect(find.textContaining('第一章'), findsAtLeastNWidgets(1));

      // 6. Tap center 48% zone hides top/bottom chrome, tapping again restores it.
      final chromeBefore = tester.widgetList<AnimatedPositioned>(find.byType(AnimatedPositioned)).first;
      expect(chromeBefore.top, 0);

      await tester.tapAt(const Offset(195, 400));
      await tester.pumpAndSettle();
      final chromeHidden = tester.widgetList<AnimatedPositioned>(find.byType(AnimatedPositioned)).first;
      expect(chromeHidden.top, lessThan(0));

      await tester.tapAt(const Offset(195, 400));
      await tester.pumpAndSettle();
      final chromeRestored = tester.widgetList<AnimatedPositioned>(find.byType(AnimatedPositioned)).first;
      expect(chromeRestored.top, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('toggles between paged and vertical scroll modes and persists preference', (tester) async {
      await pumpReader(tester);

      expect(find.byType(PageView), findsOneWidget);
      expect(find.text('翻页'), findsOneWidget);

      // Tap '翻页' capsule -> switches to vertical scroll mode ('滚屏').
      await tester.tap(find.text('翻页'));
      await tester.pumpAndSettle();

      expect(find.text('滚屏'), findsOneWidget);
      expect(find.byType(PageView), findsNothing);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(find.text('穿书介入'), findsOneWidget);

      final prefsAfterScroll = await SharedPreferences.getInstance();
      expect(prefsAfterScroll.getBool('storyfork_reader_paged_v1'), isFalse);

      // Tap '滚屏' capsule -> switches back to horizontal paged mode ('翻页').
      await tester.tap(find.text('滚屏'));
      await tester.pumpAndSettle();

      expect(find.text('翻页'), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);

      final prefsAfterPaged = await SharedPreferences.getInstance();
      expect(prefsAfterPaged.getBool('storyfork_reader_paged_v1'), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders cleanly across all 3 paper themes on 390x844 and navigates via 穿书介入', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details);
      addTearDown(() => FlutterError.onError = oldOnError);

      final controller = await pumpReader(tester, theme: PaperThemeMode.ricePaper);

      for (final mode in PaperThemeMode.values) {
        await controller.setPaperTheme(mode);
        await tester.pumpAndSettle();
      }

      // Also verify typography toggle and font scaling on 390px narrow screen.
      await tester.tap(find.text('宋体'));
      await tester.pumpAndSettle();
      expect(find.text('黑体'), findsOneWidget);

      await tester.tap(find.byTooltip('放大字号'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('缩小字号'));
      await tester.pumpAndSettle();

      expect(errors, isEmpty, reason: errors.map((e) => e.exceptionAsString()).join('\n'));

      // Tap '穿书介入' -> navigates to StoryForkScreen cleanly.
      await tester.tap(find.text('穿书介入'));
      await tester.pumpAndSettle();
      expect(find.text('硬刚'), findsOneWidget);
      expect(find.text('智取'), findsOneWidget);
      expect(find.text('变数'), findsOneWidget);
      expect(errors, isEmpty, reason: errors.map((e) => e.exceptionAsString()).join('\n'));
    });

    testWidgets('renders safe empty states for missing novelId and empty chapters without throwing', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details);
      addTearDown(() => FlutterError.onError = oldOnError);

      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = AppController();
      await controller.init();
      addTearDown(controller.dispose);

      // 1. Missing novelId renders friendly empty state with back button.
      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: ReaderScreen(
            controller: controller,
            novelId: 'non_existent_novel_id',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('未找到对应书籍，可能已被移除'), findsOneWidget);
      expect(find.text('返回书架'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. Novel with empty chapters list renders safe empty state.
      final emptyNovel = Novel(
        id: 'empty_chapters_novel',
        title: '空卷宗测试',
        author: '测试作者',
        chapters: const [],
        addedAt: DateTime(2026, 1, 1),
      );
      await controller.addNovel(emptyNovel);

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.parchment),
          home: ReaderScreen(
            controller: controller,
            novelId: emptyNovel.id,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('本书暂无可读章节'), findsOneWidget);
      expect(find.text('返回书架'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(errors, isEmpty, reason: errors.map((e) => e.exceptionAsString()).join('\n'));
    });

    testWidgets('distinguishes multiple parallel branches in same chapter by branch.title with zero overflow on 390x844', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details);
      addTearDown(() => FlutterError.onError = oldOnError);

      final controller = await pumpReader(tester);
      final novel = controller.novels.first;
      final chapter = novel.chapters.first;

      await controller.saveBranch(
        ForkBranch(
          id: 'branch_same_ch_1',
          novelId: novel.id,
          chapterIndex: 0,
          chapterTitle: chapter.title,
          title: '线一：演武场当众掀桌硬刚长老并夺回残玉的极长标题测试省略号防溢出',
          originalExcerpt: chapter.content.substring(0, 40),
          turns: [
            ForkTurn(
              userAction: '直接亮出残玉威压全场',
              narrative: '青光冲霄，演武场石板寸寸龟裂。',
              choices: const ['乘胜追击', '收势观察'],
              createdAt: DateTime(2026, 1, 1, 10, 0),
            ),
          ],
          updatedAt: DateTime(2026, 1, 1, 10, 0),
        ),
      );
      await controller.saveBranch(
        ForkBranch(
          id: 'branch_same_ch_2',
          novelId: novel.id,
          chapterIndex: 0,
          chapterTitle: chapter.title,
          title: '线二：暗中结盟外门师姐借刀杀人',
          originalExcerpt: chapter.content.substring(0, 40),
          turns: const [],
          updatedAt: DateTime(2026, 1, 1, 10, 5),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('平行世界存档'));
      await tester.pumpAndSettle();

      expect(find.text('线一：演武场当众掀桌硬刚长老并夺回残玉的极长标题测试省略号防溢出'), findsOneWidget);
      expect(find.text('线二：暗中结盟外门师姐借刀杀人'), findsOneWidget);
      expect(find.text('${chapter.title} · 已推演 1 幕平行剧情'), findsOneWidget);
      expect(find.text('${chapter.title} · 已推演 0 幕平行剧情'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(errors, isEmpty, reason: errors.map((e) => e.exceptionAsString()).join('\n'));
    });

    testWidgets('switching chapter in scroll mode then returning to paged mode lands on chapter page 1 with zero overflow', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details);
      addTearDown(() => FlutterError.onError = oldOnError);

      await pumpReader(tester);

      // Switch to scroll mode.
      await tester.tap(find.text('翻页'));
      await tester.pumpAndSettle();
      expect(find.text('滚屏'), findsOneWidget);
      expect(find.byType(PageView), findsNothing);

      // Switch to Chapter 2 via chapters bottom sheet while in scroll mode.
      await tester.tap(find.byTooltip('目录'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('第二章').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('第二章'), findsAtLeastNWidgets(1));

      // Switch back to paged mode -> should land cleanly on Chapter 2, page 1.
      await tester.tap(find.text('滚屏'));
      await tester.pumpAndSettle();
      expect(find.text('翻页'), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);
      expect(find.textContaining(RegExp(r'第 1 / \d+ 页 · .*第二章')), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(errors, isEmpty, reason: errors.map((e) => e.exceptionAsString()).join('\n'));
    });

    testWidgets('chapters sheet supports case-insensitive search, clear, no-match empty state, sort toggle, accurate jump, and branch badges', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details);

      try {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = AppController();
        await controller.init();
        addTearDown(controller.dispose);

        final customNovel = Novel(
          id: 'novel_toc_features',
          title: '星海残卷',
          author: '测试作者',
          chapters: const [
            Chapter(title: '第一章 Alpha 启程', content: '第一章正文内容，少年踏上征途。'),
            Chapter(title: '第二章 暗巷风云', content: '第二章正文内容，夜雨打湿石板。'),
            Chapter(title: '第三章 Omega 终章与超长副标题用于验证窄屏省略号防溢出', content: '第三章正文内容，星门缓缓开启。'),
          ],
          addedAt: DateTime(2026, 1, 1),
        );
        await controller.addNovel(customNovel);

        // Add 2 branches on chapter 0 and 1 branch on chapter 2.
        await controller.saveBranch(
          ForkBranch(
            id: 'toc_branch_1',
            novelId: customNovel.id,
            chapterIndex: 0,
            chapterTitle: customNovel.chapters[0].title,
            title: '分支一',
            originalExcerpt: '摘录1',
            turns: const [],
            updatedAt: DateTime(2026, 1, 1, 10, 0),
          ),
        );
        await controller.saveBranch(
          ForkBranch(
            id: 'toc_branch_2',
            novelId: customNovel.id,
            chapterIndex: 0,
            chapterTitle: customNovel.chapters[0].title,
            title: '分支二',
            originalExcerpt: '摘录2',
            turns: const [],
            updatedAt: DateTime(2026, 1, 1, 10, 5),
          ),
        );
        await controller.saveBranch(
          ForkBranch(
            id: 'toc_branch_3',
            novelId: customNovel.id,
            chapterIndex: 2,
            chapterTitle: customNovel.chapters[2].title,
            title: '终章分支',
            originalExcerpt: '摘录3',
            turns: const [],
            updatedAt: DateTime(2026, 1, 1, 10, 10),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
            home: ReaderScreen(
              controller: controller,
              novelId: customNovel.id,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open chapters sheet.
        await tester.tap(find.byTooltip('目录'));
        await tester.pumpAndSettle();

        final sheet = find.byType(BottomSheet);
        Finder inSheet(Finder matching) => find.descendant(of: sheet, matching: matching);

        expect(inSheet(find.text('目录')), findsOneWidget);
        expect(inSheet(find.text('共 3 章')), findsOneWidget);
        expect(inSheet(find.text('正序')), findsOneWidget);
        // Verify branch count badges on chapter 0 (⚡ 2) and chapter 2 (⚡ 1).
        expect(inSheet(find.text('⚡ 2')), findsOneWidget);
        expect(inSheet(find.text('⚡ 1')), findsOneWidget);
        expect(inSheet(find.byIcon(Icons.check_circle_rounded)), findsOneWidget);

        // 1. Search with case-insensitive keyword 'omega' -> matches chapter 2 only.
        await tester.enterText(inSheet(find.byType(TextField)), 'omega');
        await tester.pumpAndSettle();
        expect(inSheet(find.textContaining('第三章 Omega')), findsOneWidget);
        expect(inSheet(find.text('第一章 Alpha 启程')), findsNothing);
        expect(inSheet(find.text('第二章 暗巷风云')), findsNothing);

        // 2. Search with non-matching keyword -> shows empty hint.
        await tester.enterText(inSheet(find.byType(TextField)), '不存在的章节名');
        await tester.pumpAndSettle();
        expect(inSheet(find.text('未找到匹配章节')), findsOneWidget);

        // 3. Clear search -> restores all 3 chapters.
        await tester.tap(inSheet(find.byTooltip('清除搜索')));
        await tester.pumpAndSettle();
        expect(inSheet(find.text('未找到匹配章节')), findsNothing);
        expect(inSheet(find.text('第一章 Alpha 启程')), findsOneWidget);
        expect(inSheet(find.text('第二章 暗巷风云')), findsOneWidget);

        // 4. Toggle descending sort -> chapter 2 appears above chapter 0.
        await tester.tap(inSheet(find.text('正序')));
        await tester.pumpAndSettle();
        expect(inSheet(find.text('倒序')), findsOneWidget);
        final ch3Dy = tester.getTopLeft(inSheet(find.textContaining('第三章 Omega'))).dy;
        final ch1Dy = tester.getTopLeft(inSheet(find.text('第一章 Alpha 启程'))).dy;
        expect(ch3Dy, lessThan(ch1Dy));

        // 5. Tap chapter 2 while in descending order -> jumps to originalIndex 2.
        await tester.tap(inSheet(find.textContaining('第三章 Omega')));
        await tester.pumpAndSettle();
        final updatedAfterDescTap = controller.novels.firstWhere((n) => n.id == customNovel.id);
        expect(updatedAfterDescTap.currentChapterIndex, 2);

        // 6. Re-open chapters sheet, filter for '暗巷', and tap -> jumps to originalIndex 1.
        await tester.tap(find.byTooltip('目录'));
        await tester.pumpAndSettle();
        await tester.enterText(inSheet(find.byType(TextField)), '暗巷');
        await tester.pumpAndSettle();
        await tester.tap(inSheet(find.text('第二章 暗巷风云')));
        await tester.pumpAndSettle();
        final updatedAfterSearchTap = controller.novels.firstWhere((n) => n.id == customNovel.id);
        expect(updatedAfterSearchTap.currentChapterIndex, 1);

        expect(tester.takeException(), isNull);
      } finally {
        FlutterError.onError = oldOnError;
      }
      expect(errors, isEmpty, reason: errors.map((e) => e.exceptionAsString()).join('\n'));
    });

    testWidgets('persists serif/sans typography preference in SharedPreferences and restores on rebuild', (tester) async {
      final controller = await pumpReader(tester);
      final novelId = controller.novels.first.id;

      // Default is serif ('宋体').
      expect(find.text('宋体'), findsOneWidget);

      // Toggle to sans ('黑体') and verify SharedPreferences persistence.
      await tester.tap(find.text('宋体'));
      await tester.pumpAndSettle();
      expect(find.text('黑体'), findsOneWidget);

      final prefsAfterSans = await SharedPreferences.getInstance();
      expect(prefsAfterSans.getBool('storyfork_reader_serif_v1'), isFalse);

      // Unmount and recreate ReaderScreen -> should restore '黑体'.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: ReaderScreen(
            controller: controller,
            novelId: novelId,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('黑体'), findsOneWidget);

      // Toggle back to serif ('宋体') and verify persistence updates to true.
      await tester.tap(find.text('黑体'));
      await tester.pumpAndSettle();
      expect(find.text('宋体'), findsOneWidget);

      final prefsAfterSerif = await SharedPreferences.getInstance();
      expect(prefsAfterSerif.getBool('storyfork_reader_serif_v1'), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chapters sheet renders with zero overflow across all 3 paper themes on 390x844', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add(details);

      try {
        final controller = await pumpReader(tester, theme: PaperThemeMode.ricePaper);
        final novel = controller.novels.first;
        await controller.saveBranch(
          ForkBranch(
            id: 'theme_sheet_branch',
            novelId: novel.id,
            chapterIndex: 0,
            chapterTitle: novel.chapters.first.title,
            title: '三主题角标测试分支',
            originalExcerpt: '摘录',
            turns: const [],
            updatedAt: DateTime(2026, 1, 1),
          ),
        );

        for (final mode in PaperThemeMode.values) {
          await controller.setPaperTheme(mode);
          await tester.pumpAndSettle();

          await tester.tap(find.byTooltip('目录'));
          await tester.pumpAndSettle();
          expect(find.text('目录'), findsOneWidget);
          expect(find.text('⚡ 1'), findsOneWidget);

          // Close bottom sheet before switching to the next theme.
          Navigator.of(tester.element(find.text('目录'))).pop();
          await tester.pumpAndSettle();
        }

        expect(tester.takeException(), isNull);
      } finally {
        FlutterError.onError = oldOnError;
      }
      expect(errors, isEmpty, reason: errors.map((e) => e.exceptionAsString()).join('\n'));
    });

    testWidgets('persists paged reading progress per novel and restores page on rebuild', (tester) async {
      final controller = await pumpReader(tester);
      final novelId = controller.novels.first.id;

      // Confirm Chapter 1 has multiple pages and starts on page 1.
      final footerFinder = find.textContaining(RegExp(r'第 \d+ / \d+ 页'));
      expect(footerFinder, findsOneWidget);
      final initialText = tester.widget<Text>(footerFinder).data ?? '';
      final initialMatch = RegExp(r'第 (\d+) / (\d+) 页').firstMatch(initialText);
      expect(initialMatch, isNotNull);
      expect(int.parse(initialMatch!.group(1)!), 1);
      final totalPages = int.parse(initialMatch.group(2)!);
      expect(totalPages, greaterThanOrEqualTo(2));

      // Flip forward to page 2 (and page 3 if available).
      final targetDisplayPage = totalPages >= 3 ? 3 : 2;
      for (var step = 1; step < targetDisplayPage; step++) {
        await tester.tapAt(const Offset(360, 400));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('第 $targetDisplayPage / $totalPages 页'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      final savedRaw = prefs.getString('storyfork_reader_progress_v1_$novelId');
      expect(savedRaw, isNotNull);
      expect(savedRaw!.startsWith('0:'), isTrue);

      // Destroy and recreate ReaderScreen -> automatically restores targetDisplayPage.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: ReaderScreen(
            controller: controller,
            novelId: novelId,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('第 $targetDisplayPage / $totalPages 页'), findsOneWidget);
      final restoredPageView = tester.widget<PageView>(find.byType(PageView));
      expect(restoredPageView.controller?.page?.round(), targetDisplayPage - 1);

      // Switching to Chapter 2 overwrites Chapter 1's progress so rebuild lands on Chapter 2 page 1.
      await tester.tap(find.byTooltip('目录'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('第二章').last);
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'第 1 / \d+ 页 · .*第二章')), findsOneWidget);

      final prefsAfterChapterSwitch = await SharedPreferences.getInstance();
      expect(
        prefsAfterChapterSwitch.getString('storyfork_reader_progress_v1_$novelId'),
        startsWith('1:0.'),
      );

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: ReaderScreen(
            controller: controller,
            novelId: novelId,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'第 1 / \d+ 页 · .*第二章')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('restores proportional page without out-of-bounds after font size increases or decreases', (tester) async {
      final controller = await pumpReader(tester);
      final novelId = controller.novels.first.id;

      // Read Chapter 1 total pages at default font size.
      final footerFinder = find.textContaining(RegExp(r'第 \d+ / \d+ 页'));
      final initialMatch =
          RegExp(r'第 (\d+) / (\d+) 页').firstMatch(tester.widget<Text>(footerFinder).data ?? '');
      expect(initialMatch, isNotNull);
      final originalTotal = int.parse(initialMatch!.group(2)!);
      expect(originalTotal, greaterThanOrEqualTo(2));

      // Navigate to the last page (ratio = 1.0) so proportional mapping is deterministic.
      for (var step = 1; step < originalTotal; step++) {
        await tester.tapAt(const Offset(360, 400));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('第 $originalTotal / $originalTotal 页'), findsOneWidget);

      // 1. Increase font size, destroy, and rebuild -> restores proportionally and stays in bounds.
      await controller.setFontSize(24.0);
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: ReaderScreen(
            controller: controller,
            novelId: novelId,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final largeMatch =
          RegExp(r'第 (\d+) / (\d+) 页').firstMatch(tester.widget<Text>(footerFinder).data ?? '');
      expect(largeMatch, isNotNull);
      final largePage = int.parse(largeMatch!.group(1)!);
      final largeTotal = int.parse(largeMatch.group(2)!);
      expect(largeTotal, greaterThanOrEqualTo(originalTotal));
      expect(largePage, inInclusiveRange(1, largeTotal));
      expect(largePage, largeTotal);

      // 2. Flip to roughly mid-chapter, shrink font size sharply, destroy, and rebuild -> in bounds.
      final midPageIndex = largeTotal ~/ 2;
      for (var i = largeTotal - 1; i > midPageIndex; i--) {
        await tester.drag(find.byType(PageView), const Offset(300, 0));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('第 ${midPageIndex + 1} / $largeTotal 页'), findsOneWidget);
      final savedRatio = midPageIndex / (largeTotal - 1);

      await controller.setFontSize(14.0);
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: ReaderScreen(
            controller: controller,
            novelId: novelId,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final smallMatch =
          RegExp(r'第 (\d+) / (\d+) 页').firstMatch(tester.widget<Text>(footerFinder).data ?? '');
      expect(smallMatch, isNotNull);
      final smallPage = int.parse(smallMatch!.group(1)!);
      final smallTotal = int.parse(smallMatch.group(2)!);
      final expectedSmallPage =
          (savedRatio * (smallTotal - 1)).round().clamp(0, smallTotal - 1) + 1;
      expect(smallPage, inInclusiveRange(1, smallTotal));
      expect(smallPage, expectedSmallPage);
      expect(tester.takeException(), isNull);
    });

    testWidgets('re-selecting current chapter from chapters sheet in paged mode resets to page 1', (tester) async {
      final controller = await pumpReader(tester);
      final novelId = controller.novels.first.id;
      final chapterTitle = controller.novels.first.chapters.first.title;

      // Flip to page 2 in Chapter 1.
      await tester.tapAt(const Offset(360, 400));
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'第 2 / \d+ 页')), findsOneWidget);

      // Open chapters sheet and tap the already-active Chapter 1.
      await tester.tap(find.byTooltip('目录'));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      await tester.tap(find.descendant(of: sheet, matching: find.text(chapterTitle)));
      await tester.pumpAndSettle();

      // Should jump back to page 1 and persist ratio 0.0.
      expect(find.textContaining(RegExp(r'第 1 / \d+ 页')), findsOneWidget);
      final pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView.controller?.page?.round(), 0);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('storyfork_reader_progress_v1_$novelId'), startsWith('0:0.0'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('safely falls back to page 1 when SharedPreferences contains corrupted progress string', (tester) async {
      const corruptSamples = [
        'not_a_valid_progress',
        ':',
        'abc:0.5',
        '0:NaN',
        '0:Infinity',
        '-2:0.5',
        '0:0.5:extra',
      ];

      for (final corrupt in corruptSamples) {
        final controller = await pumpReader(
          tester,
          initialPrefs: {
            'storyfork_reader_progress_v1_sample_novel_001': corrupt,
          },
        );
        // Ensure we also test with the actual novel id if different from sample_novel_001.
        final novelId = controller.novels.first.id;
        if (novelId != 'sample_novel_001') {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('storyfork_reader_progress_v1_$novelId', corrupt);
          await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
          await tester.pumpAndSettle();
          await tester.pumpWidget(
            MaterialApp(
              theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
              home: ReaderScreen(
                controller: controller,
                novelId: novelId,
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        expect(find.textContaining(RegExp(r'第 1 / \d+ 页')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
