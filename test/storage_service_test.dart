import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyfork/core/state/app_controller.dart';
import 'package:storyfork/core/theme/storyfork_theme.dart';
import 'package:storyfork/models/story_models.dart';
import 'package:storyfork/services/sample_novel.dart';
import 'package:storyfork/services/storage_service.dart';

void main() {
  const novelsKey = 'storyfork_novels_v1';
  const branchesKey = 'storyfork_branches_v1';
  const apiConfigKey = 'storyfork_api_config_v1';
  const paperThemeKey = 'storyfork_paper_theme_v2';
  const fontSizeKey = 'storyfork_font_size_v1';
  const showcaseSeededKey = 'storyfork_showcase_v2_seeded';

  group('StorageService & story_models fault tolerance (iss-23)', () {
    test('loadBranches skips non-Map, invalid-id, and empty {} ghost entries while preserving valid branches', () async {
      final validFirst = ForkBranch(
        id: 'branch_good_1',
        novelId: 'novel_1',
        chapterIndex: 0,
        chapterTitle: '第一章 演武场',
        title: '前置合法分支',
        originalExcerpt: '原著摘录一',
        turns: const [],
        updatedAt: DateTime(2026, 12, 1, 10, 0),
      );
      final validLast = ForkBranch(
        id: 'branch_good_2',
        novelId: 'novel_1',
        chapterIndex: 1,
        chapterTitle: '第二章 藏经阁',
        title: '后置合法分支',
        originalExcerpt: '原著摘录二',
        turns: const [],
        updatedAt: DateTime(2026, 12, 1, 11, 0),
      );

      final payload = jsonEncode([
        validFirst.toJson(),
        'not-a-map',
        42,
        null,
        <String, dynamic>{},
        {'id': '', 'novelId': 'novel_1'},
        {'id': '   ', 'novelId': 'novel_1'},
        {'id': 999, 'novelId': 'novel_1'},
        {'id': 'branch_missing_novel'},
        {'id': 'branch_bad_novel', 'novelId': ['bad']},
        validLast.toJson(),
      ]);

      SharedPreferences.setMockInitialValues({branchesKey: payload});
      final storage = StorageService();
      final loaded = await storage.loadBranches();

      expect(loaded.map((b) => b.id).toList(), ['branch_good_1', 'branch_good_2']);
      expect(loaded.first.title, '前置合法分支');
      expect(loaded.last.title, '后置合法分支');
    });

    test('loadBranches falls back to empty list on non-List root, broken JSON, or wrong pref type', () async {
      final storage = StorageService();

      SharedPreferences.setMockInitialValues({branchesKey: '{"not":"a list"}'});
      expect(await storage.loadBranches(), isEmpty);

      SharedPreferences.setMockInitialValues({branchesKey: '{broken json'});
      expect(await storage.loadBranches(), isEmpty);

      SharedPreferences.setMockInitialValues({branchesKey: 12345});
      expect(await storage.loadBranches(), isEmpty);
    });

    test('loadNovels skips non-Map, bad-type id, and empty {} ghost entries while preserving imported novels', () async {
      final importedA = Novel(
        id: 'imported_a',
        title: '剑来（私藏）',
        author: '烽火戏诸侯',
        chapters: const [Chapter(title: '第一章 惊蛰', content: '小镇少年陈平安。')],
        addedAt: DateTime(2026, 12, 1, 8, 0),
      );
      final importedB = Novel(
        id: 'imported_b',
        title: '诡秘之主（私藏）',
        author: '爱潜水的乌贼',
        chapters: const [Chapter(title: '第一章 绯红', content: '周明瑞从梦中惊醒。')],
        addedAt: DateTime(2026, 12, 1, 9, 0),
      );

      final payload = jsonEncode([
        importedA.toJson(),
        'corrupt-string',
        123,
        null,
        <String, dynamic>{},
        {'id': '', 'title': '空ID幽灵书'},
        {'id': '   ', 'title': '空白ID幽灵书'},
        {'id': 777, 'title': '数字ID坏书'},
        importedB.toJson(),
      ]);

      SharedPreferences.setMockInitialValues({
        novelsKey: payload,
        showcaseSeededKey: true,
      });

      final storage = StorageService();
      final loaded = await storage.loadNovels();

      expect(loaded.map((n) => n.id).toList(), ['imported_a', 'imported_b']);
      expect(loaded[0].title, '剑来（私藏）');
      expect(loaded[1].title, '诡秘之主（私藏）');
    });

    test('Novel.decodeList throws FormatException on non-List root and loadNovels falls back to showcase safely', () async {
      expect(
        () => Novel.decodeList('{"id":"not_a_list"}'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Novels root must be a JSON list'),
          ),
        ),
      );

      const badRootRaw = '{"unexpected":"object"}';
      SharedPreferences.setMockInitialValues({
        novelsKey: badRootRaw,
        showcaseSeededKey: true,
      });

      final storage = StorageService();
      final loaded = await storage.loadNovels();
      final expectedShowcase = SampleNovelFactory.createCuratedShowcase();

      expect(loaded.map((n) => n.id).toList(), expectedShowcase.map((n) => n.id).toList());
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(novelsKey), badRootRaw);
    });

    test('loadNovels falls back to showcase when all entries are corrupted without overwriting raw storage', () async {
      const allCorruptedRaw = '[123, "bad", {}, {"id": 456}, {"id": ""}]';
      SharedPreferences.setMockInitialValues({
        novelsKey: allCorruptedRaw,
        showcaseSeededKey: true,
      });

      final storage = StorageService();
      final loaded = await storage.loadNovels();
      final expectedShowcase = SampleNovelFactory.createCuratedShowcase();

      expect(loaded.length, expectedShowcase.length);
      expect(loaded.map((n) => n.id).toList(), expectedShowcase.map((n) => n.id).toList());

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(novelsKey), allCorruptedRaw);
    });

    test('ForkBranch.fromJson and Novel.fromJson skip bad turns/chapters and sanitize double, NaN, Infinity, and negative indices', () {
      final branch = ForkBranch.fromJson({
        'id': 'branch_numeric_guard',
        'novelId': 'novel_numeric_guard',
        'chapterIndex': 3.8,
        'parentTurnIndex': 2.9,
        'chapterTitle': '第四章',
        'title': '数值容错分支',
        'originalExcerpt': '摘录',
        'turns': [
          {
            'userAction': '第一幕好行动',
            'narrative': '第一幕好正文',
            'choices': ['继续'],
            'createdAt': '2026-12-01T10:00:00.000',
          },
          'not-a-map',
          {'userAction': 123, 'narrative': '坏字段类型'},
          {'userAction': '坏正文类型', 'narrative': ['list-not-string']},
          {1: 'non-string-key'},
          {
            'userAction': '第二幕好行动',
            'narrative': '第二幕好正文',
            'choices': ['收尾'],
            'createdAt': '2026-12-01T10:05:00.000',
          },
        ],
        'updatedAt': '2026-12-01T10:06:00.000',
      });

      expect(branch.chapterIndex, 3);
      expect(branch.parentTurnIndex, 2);
      expect(branch.turns.length, 2);
      expect(branch.turns[0].userAction, '第一幕好行动');
      expect(branch.turns[1].userAction, '第二幕好行动');

      final nanBranch = ForkBranch.fromJson({
        'id': 'branch_nan',
        'novelId': 'novel_nan',
        'chapterIndex': double.nan,
        'parentTurnIndex': double.infinity,
      });
      expect(nanBranch.chapterIndex, 0);
      expect(nanBranch.parentTurnIndex, isNull);

      final negBranch = ForkBranch.fromJson({
        'id': 'branch_neg',
        'novelId': 'novel_neg',
        'chapterIndex': -7,
        'parentTurnIndex': -4,
      });
      expect(negBranch.chapterIndex, 0);
      expect(negBranch.parentTurnIndex, 0);

      final novel = Novel.fromJson({
        'id': 'novel_chapter_guard',
        'title': '容错之书',
        'author': '测试',
        'currentChapterIndex': 2.7,
        'chapters': [
          {'title': '第一章', 'content': '正文一'},
          'broken-chapter',
          {'title': 999, 'content': '标题错类型'},
          {'title': '内容错类型', 'content': {'bad': true}},
          {1: 'non-string-key'},
          {'title': '第二章', 'content': '正文二'},
        ],
      });

      expect(novel.currentChapterIndex, 2);
      expect(novel.chapters.length, 2);
      expect(novel.chapters[0].title, '第一章');
      expect(novel.chapters[1].title, '第二章');

      final badIndexNovel = Novel.fromJson({
        'id': 'novel_bad_idx',
        'currentChapterIndex': double.negativeInfinity,
      });
      expect(badIndexNovel.currentChapterIndex, 0);

      final negIndexNovel = Novel.fromJson({
        'id': 'novel_neg_idx',
        'currentChapterIndex': -12,
      });
      expect(negIndexNovel.currentChapterIndex, 0);

      expect(
        () => Chapter.fromJson({'title': 123, 'content': 'ok'}),
        throwsFormatException,
      );
      expect(
        () => ForkTurn.fromJson({'userAction': 'ok', 'narrative': 456}),
        throwsFormatException,
      );
      expect(() => ForkBranch.fromJson({}), throwsFormatException);
      expect(() => Novel.fromJson({}), throwsFormatException);
    });

    test('ForkTurn.fromJson preserves narrative with bad storyState, bad characters, non-List choices, non-String createdAt, and negative affinity/delta', () {
      // 1. Corrupt storyState container (non-Map and non-String-key Map) degrades to null without losing narrative
      final turnWithBadStateType = ForkTurn.fromJson({
        'userAction': '拔剑出鞘',
        'narrative': '剑鸣震彻演武场，正文必须完整保留。',
        'choices': 'not-a-list',
        'storyState': 'corrupted-state-string',
        'createdAt': 987654321,
      });
      expect(turnWithBadStateType.userAction, '拔剑出鞘');
      expect(turnWithBadStateType.narrative, '剑鸣震彻演武场，正文必须完整保留。');
      expect(turnWithBadStateType.choices, isEmpty);
      expect(turnWithBadStateType.storyState, isNull);
      expect(turnWithBadStateType.createdAt, isA<DateTime>());

      final turnWithNonStringKeyState = ForkTurn.fromJson({
        'userAction': '暗中布阵',
        'narrative': '阵纹隐入青砖，正文仍完整保留。',
        'choices': ['破阵', 2],
        'storyState': <dynamic, dynamic>{1: 'invalid-key'},
        'createdAt': 'not-a-valid-iso-date',
      });
      expect(turnWithNonStringKeyState.narrative, '阵纹隐入青砖，正文仍完整保留。');
      expect(turnWithNonStringKeyState.choices, ['破阵', '2']);
      expect(turnWithNonStringKeyState.storyState, isNull);

      // 2. StoryState with mixed bad characters & negative affinity/delta
      final turnWithPartialState = ForkTurn.fromJson({
        'userAction': '当众揭穿养魂佩',
        'narrative': '苏清婉脸色骤变。',
        'choices': ['继续逼问'],
        'storyState': {
          'protagonistStatus': 123,
          'status': '残玉初醒',
          'location': ['bad-location'],
          'assets': 'not-a-list',
          'characters': [
            'not-a-map',
            <dynamic, dynamic>{1: 'non-string-key'},
            {
              'name': '苏清婉',
              'attitude': '敌意暴涨',
              'affinity': -35,
              'delta': -25.6,
            },
            {
              'name': 404,
              'attitude': null,
              'affinity': double.nan,
              'delta': double.infinity,
            },
          ],
        },
        'createdAt': '2026-12-01T12:00:00.000',
      });

      expect(turnWithPartialState.narrative, '苏清婉脸色骤变。');
      expect(turnWithPartialState.storyState, isNotNull);
      expect(turnWithPartialState.storyState!.protagonistStatus, '残玉初醒');
      expect(turnWithPartialState.storyState!.location, '');
      expect(turnWithPartialState.storyState!.assets, isEmpty);
      expect(turnWithPartialState.storyState!.characters.length, 2);
      expect(turnWithPartialState.storyState!.characters[0].name, '苏清婉');
      expect(turnWithPartialState.storyState!.characters[0].affinity, -35);
      expect(turnWithPartialState.storyState!.characters[0].delta, -25);
      expect(turnWithPartialState.storyState!.characters[1].name, '未知人物');
      expect(turnWithPartialState.storyState!.characters[1].attitude, '观望');
      expect(turnWithPartialState.storyState!.characters[1].affinity, 0);
      expect(turnWithPartialState.storyState!.characters[1].delta, 0);
    });

    test('ForkBranch.fromJson and Novel.fromJson keep primary entities when non-core fields have wrong types', () {
      final branch = ForkBranch.fromJson({
        'id': 'branch_soft_fields',
        'novelId': 'novel_soft_fields',
        'chapterIndex': 'wrong',
        'chapterTitle': 123,
        'title': false,
        'originalExcerpt': ['bad'],
        'turns': 'not-a-list',
        'updatedAt': 123456,
        'parentBranchId': 999,
        'parentTurnIndex': 'bad',
      });

      expect(branch.id, 'branch_soft_fields');
      expect(branch.novelId, 'novel_soft_fields');
      expect(branch.chapterIndex, 0);
      expect(branch.chapterTitle, '');
      expect(branch.title, '平行世界分支');
      expect(branch.originalExcerpt, '');
      expect(branch.turns, isEmpty);
      expect(branch.parentBranchId, isNull);
      expect(branch.parentTurnIndex, isNull);
      expect(branch.updatedAt, isA<DateTime>());

      final novel = Novel.fromJson({
        'id': 'novel_soft_fields',
        'title': 404,
        'author': {'bad': true},
        'chapters': 'not-a-list',
        'currentChapterIndex': 'bad',
        'isSample': 'yes',
        'addedAt': 20261201,
      });

      expect(novel.id, 'novel_soft_fields');
      expect(novel.title, '未命名小说');
      expect(novel.author, '本地导入');
      expect(novel.chapters, isEmpty);
      expect(novel.currentChapterIndex, 0);
      expect(novel.isSample, isFalse);
      expect(novel.addedAt, isA<DateTime>());
    });

    test('ApiConfig.fromJson preserves valid fields on partial corruption and loadApiConfig falls back on non-Map/broken JSON', () async {
      final partial = ApiConfig.fromJson({
        'baseUrl': 'https://custom.api.example/v1',
        'apiKey': 'sk-keep-me-safe',
        'model': 12345,
        'readerPersona': ['corrupted-list'],
      });

      expect(partial.baseUrl, 'https://custom.api.example/v1');
      expect(partial.apiKey, 'sk-keep-me-safe');
      expect(partial.model, 'deepseek-chat');
      expect(partial.readerPersona, const ApiConfig().readerPersona);
      expect(partial.isConfigured, isTrue);

      final storage = StorageService();

      SharedPreferences.setMockInitialValues({apiConfigKey: '[1, 2, 3]'});
      final fromList = await storage.loadApiConfig();
      expect(fromList.baseUrl, const ApiConfig().baseUrl);
      expect(fromList.apiKey, '');

      SharedPreferences.setMockInitialValues({apiConfigKey: '{invalid json'});
      final fromBroken = await storage.loadApiConfig();
      expect(fromBroken.model, const ApiConfig().model);

      SharedPreferences.setMockInitialValues({apiConfigKey: 999});
      final fromWrongType = await storage.loadApiConfig();
      expect(fromWrongType.apiKey, '');
    });

    test('loadFontSize clamps bounds, accepts int, and rejects NaN, Infinity, and wrong types', () async {
      final storage = StorageService();

      SharedPreferences.setMockInitialValues({fontSizeKey: 6.0});
      expect(await storage.loadFontSize(), 14.0);

      SharedPreferences.setMockInitialValues({fontSizeKey: 42.5});
      expect(await storage.loadFontSize(), 26.0);

      SharedPreferences.setMockInitialValues({fontSizeKey: 20});
      expect(await storage.loadFontSize(), 20.0);

      SharedPreferences.setMockInitialValues({fontSizeKey: double.nan});
      expect(await storage.loadFontSize(), 18.0);

      SharedPreferences.setMockInitialValues({fontSizeKey: double.infinity});
      expect(await storage.loadFontSize(), 18.0);

      SharedPreferences.setMockInitialValues({fontSizeKey: '20px'});
      expect(await storage.loadFontSize(), 18.0);
    });

    test('loadPaperTheme falls back to ricePaper on unknown name or wrong stored type', () async {
      final storage = StorageService();

      SharedPreferences.setMockInitialValues({paperThemeKey: 'neon_cyberpunk'});
      expect(await storage.loadPaperTheme(), PaperThemeMode.ricePaper);

      SharedPreferences.setMockInitialValues({paperThemeKey: 404});
      expect(await storage.loadPaperTheme(), PaperThemeMode.ricePaper);

      SharedPreferences.setMockInitialValues({paperThemeKey: true});
      expect(await storage.loadPaperTheme(), PaperThemeMode.ricePaper);

      SharedPreferences.setMockInitialValues({paperThemeKey: PaperThemeMode.inkNight.name});
      expect(await storage.loadPaperTheme(), PaperThemeMode.inkNight);
    });

    test('loadNovels upgrades legacy 1-book sample shelf author and seeds all 3 curated showcase books', () async {
      final legacyDefault = SampleNovelFactory.createDefaultSample();
      final legacyBook = Novel(
        id: 'sample_storyfork_001',
        title: legacyDefault.title,
        author: 'StoryFork 内置互动范本',
        chapters: legacyDefault.chapters,
        currentChapterIndex: 1,
        isSample: true,
        addedAt: legacyDefault.addedAt,
      );

      SharedPreferences.setMockInitialValues({
        novelsKey: Novel.encodeList([legacyBook]),
      });

      final storage = StorageService();
      final loaded = await storage.loadNovels();

      expect(loaded.length, 3);
      expect(
        loaded.map((n) => n.id).toList(),
        ['sample_storyfork_001', 'sample_storyfork_002', 'sample_storyfork_003'],
      );
      expect(loaded.first.author, '白露洲 · 仙侠互动典藏');
      expect(loaded.first.currentChapterIndex, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(showcaseSeededKey), isTrue);
    });

    test('AppController.init boots cleanly with multi-key dirty storage while preserving valid novels and branches', () async {
      final validNovel = Novel(
        id: 'novel_e2e_keep',
        title: '雪中悍刀行',
        author: '烽火戏诸侯',
        chapters: const [Chapter(title: '第一章 小二上酒', content: '北凉徐凤年。')],
        addedAt: DateTime(2026, 12, 1, 12, 0),
      );
      final validBranch = ForkBranch(
        id: 'branch_e2e_keep',
        novelId: validNovel.id,
        chapterIndex: 0,
        chapterTitle: '第一章 小二上酒',
        title: '北凉改命线',
        originalExcerpt: '北凉徐凤年。',
        turns: [
          ForkTurn(
            userAction: '直接亮明身份',
            narrative: '客栈瞬间鸦雀无声。',
            choices: const ['继续饮酒'],
            createdAt: DateTime(2026, 12, 1, 12, 5),
          ),
        ],
        updatedAt: DateTime(2026, 12, 1, 12, 5),
      );

      SharedPreferences.setMockInitialValues({
        novelsKey: jsonEncode([
          'bad-novel',
          <String, dynamic>{},
          validNovel.toJson(),
        ]),
        showcaseSeededKey: 'corrupted-bool',
        branchesKey: jsonEncode([
          <String, dynamic>{},
          {'id': 123, 'novelId': validNovel.id},
          validBranch.toJson(),
        ]),
        apiConfigKey: jsonEncode({
          'baseUrl': 'https://api.openai.com/v1',
          'apiKey': 'sk-valid-e2e',
          'model': ['bad-model'],
        }),
        paperThemeKey: 12345,
        fontSizeKey: 'not-a-double',
      });

      final controller = AppController();
      await controller.init();

      expect(controller.loaded, isTrue);
      expect(controller.novels.any((n) => n.id == 'novel_e2e_keep'), isTrue);
      expect(controller.branches.map((b) => b.id).toList(), ['branch_e2e_keep']);
      expect(controller.apiConfig.baseUrl, 'https://api.openai.com/v1');
      expect(controller.apiConfig.apiKey, 'sk-valid-e2e');
      expect(controller.apiConfig.model, 'deepseek-chat');
      expect(controller.paperTheme, PaperThemeMode.ricePaper);
      expect(controller.fontSize, 18.0);
    });

    test('web/manifest.json keeps start_url as "." and sets scope to "." for GitHub Pages subpath PWA', () {
      final raw = File('web/manifest.json').readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;

      expect(decoded['start_url'], '.');
      expect(decoded['scope'], '.');
    });
  });
}
