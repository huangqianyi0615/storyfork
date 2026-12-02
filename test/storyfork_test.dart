import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:charset/charset.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyfork/core/state/app_controller.dart';
import 'package:storyfork/core/theme/storyfork_theme.dart';
import 'package:storyfork/features/settings/api_settings_sheet.dart';
import 'package:storyfork/features/story_fork/story_fork_screen.dart';
import 'package:storyfork/main.dart';
import 'package:storyfork/models/story_models.dart';
import 'package:storyfork/services/ai_story_service.dart';
import 'package:storyfork/services/chapter_parser.dart';
import 'package:storyfork/services/epub_parser.dart';
import 'package:storyfork/services/sample_novel.dart';
import 'package:storyfork/services/story_exporter.dart';
import 'package:storyfork/services/text_decoder.dart';

void main() {
  group('ChapterParser', () {
    test('splits Chinese chapters accurately', () {
      const sample = '''
序章 缘起
这是序章内容。

第一章 初入江湖
少年推开了客栈木门。

第二章 夜雨惊变
窗外惊雷炸响。
''';
      final chapters = ChapterParser.parse(sample);
      expect(chapters.length, 3);
      expect(chapters[0].title, '序章 缘起');
      expect(chapters[1].title, '第一章 初入江湖');
      expect(chapters[2].content, contains('窗外惊雷炸响'));
    });

    test('builds bounded context excerpt including previous chapter tail', () {
      final novel = SampleNovelFactory.createDefaultSample();
      final excerpt = ChapterParser.buildContextExcerpt(novel, 1, maxChars: 1200);
      expect(excerpt.length, lessThanOrEqualTo(1200));
      expect(excerpt, contains('藏经阁'));
    });
  });

  group('AiStoryService', () {
    test('parses narrative and 3 choices from delimiter block', () {
      const raw = '''
林尘冷笑一声，直接将婚书撕得粉碎。

---CHOICES---
1. 当众揭穿养魂佩的秘密
2. 转身离开演武场
3. 索要十瓶三品聚气丹
''';
      final parsed = AiStoryService.parseResponse(raw);
      expect(parsed.narrative, '林尘冷笑一声，直接将婚书撕得粉碎。');
      expect(parsed.choices.length, 3);
      expect(parsed.choices[0], '当众揭穿养魂佩的秘密');
    });

    test('resolves OpenAI-compatible chat endpoint cleanly', () {
      expect(
        AiStoryService.resolveChatEndpoint('https://api.deepseek.com/v1/'),
        'https://api.deepseek.com/v1/chat/completions',
      );
      expect(
        AiStoryService.resolveChatEndpoint(
          'https://generativelanguage.googleapis.com/v1beta/openai',
        ),
        'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',
      );
    });

    test('parses choices before state without leaking state block into choices', () {
      const raw = '''
林尘冷眼扫过演武场众人。

---CHOICES---
1. 100枚灵石买下残玉
2、300年秘境开启前先下手为强
3）99%胜算的赌局直接应战

---STATE---
{"protagonistStatus":"炼气五层","location":"坊市暗巷","assets":["暗绿残玉"],"characters":[{"name":"苏清婉","attitude":"震惊","affinity":-10,"delta":15}]}
''';
      final parsed = AiStoryService.parseResponse(raw);
      expect(parsed.narrative, '林尘冷眼扫过演武场众人。');
      expect(parsed.choices, [
        '100枚灵石买下残玉',
        '300年秘境开启前先下手为强',
        '99%胜算的赌局直接应战',
      ]);
      expect(parsed.storyState, isNotNull);
      expect(parsed.storyState!.protagonistStatus, '炼气五层');
      expect(parsed.storyState!.location, '坊市暗巷');
      expect(parsed.storyState!.characters.first.name, '苏清婉');
    });

    test('preserves leading numbers in choices when stripping bullet or numbered prefix once', () {
      const raw = '''
正文内容。
---CHOICES---
1. 100枚灵石买下残玉
- 50步之内斩断退路
2) 7日之内突破炼气六层
''';
      final parsed = AiStoryService.parseResponse(raw);
      expect(parsed.choices, [
        '100枚灵石买下残玉',
        '50步之内斩断退路',
        '7日之内突破炼气六层',
      ]);
    });

    test('visibleNarrativeWhileStreaming keeps ordinary --- text and hides partial delimiter prefixes', () {
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('林尘停步---他回头'),
        '林尘停步---他回头',
      );
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('林尘停步\n---他回头'),
        '林尘停步\n---他回头',
      );
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('林尘停步---'),
        '林尘停步---',
      );
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('精彩正文\n---ST'),
        '精彩正文',
      );
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('精彩正文\n---CHOI'),
        '精彩正文',
      );
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('精彩正文\n--'),
        '精彩正文',
      );
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('精彩正文\n-'),
        '精彩正文',
      );
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('精彩正文---ST'),
        '精彩正文',
      );
    });

    const validConfig = ApiConfig(
      baseUrl: 'https://api.example.com/v1',
      apiKey: 'sk-test-key',
      model: 'test-model',
    );

    final testBranch = ForkBranch(
      id: 'branch_ai_test',
      novelId: 'novel_ai_test',
      chapterIndex: 0,
      chapterTitle: '第一章 演武场',
      title: '第一章 · 测试分支',
      originalExcerpt: '【当前章节】苏清婉冷眼看着林尘。',
      turns: const [],
      updatedAt: DateTime(2026, 11, 30),
    );

    test('testConnection succeeds on valid JSON response and closes client', () async {
      late _MockHttpClient mockClient;
      final service = AiStoryService(
        clientFactory: () {
          mockClient = _MockHttpClient((request) async {
            expect(request.url.toString(), 'https://api.example.com/v1/chat/completions');
            final payload = utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': '连通'},
                  },
                ],
              }),
            );
            return http.StreamedResponse(Stream.value(payload), 200);
          });
          return mockClient;
        },
      );

      final result = await service.testConnection(validConfig);
      expect(result, contains('连接成功'));
      expect(result, contains('连通'));
      expect(mockClient.closed, isTrue);
    });

    test('testConnection rejects invalid baseUrl schemes and empty hosts', () async {
      final service = AiStoryService(
        clientFactory: () => _MockHttpClient((_) async {
          fail('HTTP client should not be invoked for invalid URL');
        }),
      );

      for (final badUrl in const ['not-a-url', 'ftp://example.com/v1', 'https://']) {
        await expectLater(
          service.testConnection(
            ApiConfig(baseUrl: badUrl, apiKey: 'sk-test', model: 'test-model'),
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('Base URL 格式无效'),
            ),
          ),
        );
      }
    });

    test('testConnection throws clear Chinese exceptions on non-JSON, non-Map, and HTTP errors', () async {
      // 1. Non-JSON response (with malformed UTF-8 bytes)
      late _MockHttpClient htmlClient;
      final htmlService = AiStoryService(
        clientFactory: () {
          htmlClient = _MockHttpClient((_) async {
            return http.StreamedResponse(
              Stream.value([0xFF, ...utf8.encode('<html>not json</html>')]),
              200,
            );
          });
          return htmlClient;
        },
      );
      await expectLater(
        htmlService.testConnection(validConfig),
        throwsA(
          isA<Exception>().having((e) => e.toString(), 'message', contains('不是合法 JSON')),
        ),
      );
      expect(htmlClient.closed, isTrue);

      // 2. Non-Map JSON response
      late _MockHttpClient listClient;
      final listService = AiStoryService(
        clientFactory: () {
          listClient = _MockHttpClient((_) async {
            return http.StreamedResponse(Stream.value(utf8.encode('[1, 2, 3]')), 200);
          });
          return listClient;
        },
      );
      await expectLater(
        listService.testConnection(validConfig),
        throwsA(
          isA<Exception>().having((e) => e.toString(), 'message', contains('JSON 结构异常')),
        ),
      );
      expect(listClient.closed, isTrue);

      // 3. Non-2xx status code
      late _MockHttpClient errClient;
      final errService = AiStoryService(
        clientFactory: () {
          errClient = _MockHttpClient((_) async {
            return http.StreamedResponse(
              Stream.value([0xFF, ...utf8.encode('Unauthorized')]),
              401,
            );
          });
          return errClient;
        },
      );
      await expectLater(
        errService.testConnection(validConfig),
        throwsA(
          isA<Exception>().having((e) => e.toString(), 'message', contains('HTTP 401')),
        ),
      );
      expect(errClient.closed, isTrue);
    });

    test('streamNextTurn parses SSE chunks safely with malformed UTF-8 tolerance and closes client', () async {
      late _MockHttpClient mockClient;
      final service = AiStoryService(
        clientFactory: () {
          mockClient = _MockHttpClient((request) async {
            expect(request.url.toString(), 'https://api.example.com/v1/chat/completions');
            final chunks = <List<int>>[
              utf8.encode('event: ping\n'),
              utf8.encode('data: {"choices":[{"delta":{"content":"林尘"}}]}\n'),
              [...utf8.encode('data: {"choices":[{"delta":{"content":"拔剑'), 0xFF, ...utf8.encode('出鞘"}}]}\n')],
              utf8.encode('data: not-json-keepalive\n'),
              utf8.encode('data: [DONE]\n'),
            ];
            return http.StreamedResponse(Stream.fromIterable(chunks), 200);
          });
          return mockClient;
        },
      );

      final emissions = await service
          .streamNextTurn(
            config: validConfig,
            branch: testBranch,
            userAction: '拔剑反击',
          )
          .toList();

      expect(emissions.length, 2);
      expect(emissions[0], '林尘');
      expect(emissions[1], contains('林尘拔剑'));
      expect(emissions[1], contains('出鞘'));
      expect(mockClient.closed, isTrue);
    });

    test('streamNextTurn throws on invalid URL and non-2xx HTTP status and closes client', () async {
      final badUrlService = AiStoryService(
        clientFactory: () => _MockHttpClient((_) async {
          fail('HTTP client should not be invoked for invalid URL');
        }),
      );
      await expectLater(
        badUrlService
            .streamNextTurn(
              config: const ApiConfig(
                baseUrl: 'invalid-url',
                apiKey: 'sk-test',
                model: 'test-model',
              ),
              branch: testBranch,
              userAction: '行动',
            )
            .toList(),
        throwsA(
          isA<Exception>().having((e) => e.toString(), 'message', contains('Base URL 格式无效')),
        ),
      );

      late _MockHttpClient errClient;
      final errService = AiStoryService(
        clientFactory: () {
          errClient = _MockHttpClient((_) async {
            return http.StreamedResponse(
              Stream.value(utf8.encode('{"error":"rate limit"}')),
              429,
            );
          });
          return errClient;
        },
      );
      await expectLater(
        errService
            .streamNextTurn(
              config: validConfig,
              branch: testBranch,
              userAction: '行动',
            )
            .toList(),
        throwsA(
          isA<Exception>().having((e) => e.toString(), 'message', contains('429')),
        ),
      );
      expect(errClient.closed, isTrue);
    });

    test('streamNextTurn throws TimeoutException when SSE stream idles past streamIdleTimeout', () async {
      late _MockHttpClient mockClient;
      final controller = StreamController<List<int>>();
      addTearDown(controller.close);

      final service = AiStoryService(
        streamIdleTimeout: const Duration(milliseconds: 50),
        clientFactory: () {
          mockClient = _MockHttpClient((_) async {
            controller.add(
              utf8.encode('data: {"choices":[{"delta":{"content":"开篇"}}]}\n'),
            );
            return http.StreamedResponse(controller.stream, 200);
          });
          return mockClient;
        },
      );

      final received = <String>[];
      await expectLater(
        () async {
          await for (final chunk in service.streamNextTurn(
            config: validConfig,
            branch: testBranch,
            userAction: '行动',
          )) {
            received.add(chunk);
          }
        }(),
        throwsA(isA<TimeoutException>()),
      );
      expect(received, ['开篇']);
      expect(mockClient.closed, isTrue);
    });

    test('demo mode isolates genres across curated novels and parses cleanly', () async {
      final service = AiStoryService(demoChunkDelay: Duration.zero);
      const unconfigured = ApiConfig();

      Future<ParsedStoryResult> runDemo(String novelId, String chapterTitle, String action) async {
        final branch = ForkBranch(
          id: 'branch_demo_$novelId',
          novelId: novelId,
          chapterIndex: 0,
          chapterTitle: chapterTitle,
          title: '$chapterTitle · 演示',
          originalExcerpt: '摘录',
          turns: const [],
          updatedAt: DateTime(2026, 12, 1),
        );
        final full = await service
            .streamNextTurn(config: unconfigured, branch: branch, userAction: action)
            .last;
        return AiStoryService.parseResponse(full);
      }

      final xianxia = await runDemo(
        'sample_storyfork_001',
        '第一章 演武场上的退婚书',
        '当众震碎婚书',
      );
      expect(xianxia.narrative, isNotEmpty);
      expect(xianxia.narrative, contains('青云宗'));
      expect(xianxia.narrative, contains('苏清婉'));
      expect(xianxia.narrative, isNot(contains('裴砚')));
      expect(xianxia.narrative, isNot(contains('烛龙号')));
      expect(xianxia.storyState, isNotNull);
      expect(xianxia.storyState!.location, contains('青云宗'));
      expect(xianxia.storyState!.characters.map((c) => c.name), contains('苏清婉'));
      expect(xianxia.choices.length, 3);

      final tang = await runDemo(
        'sample_storyfork_002',
        '第一章 铜壶滴漏停在子时',
        '举起织金鲛绡质问司直',
      );
      expect(tang.narrative, isNotEmpty);
      expect(tang.narrative, contains('裴砚'));
      expect(tang.narrative, contains('浑天仪'));
      expect(tang.narrative, contains('大理寺司直'));
      expect(tang.narrative, isNot(contains('苏清婉')));
      expect(tang.narrative, isNot(contains('烛龙号')));
      expect(tang.storyState, isNotNull);
      expect(tang.storyState!.characters.map((c) => c.name), contains('大理寺司直'));
      expect(tang.choices.length, 3);

      final scifi = await runDemo(
        'sample_storyfork_003',
        '第一章 提前三百年的苏醒',
        '切断舱内广播并检测热成像',
      );
      expect(scifi.narrative, isNotEmpty);
      expect(scifi.narrative, contains('苏航'));
      expect(scifi.narrative, contains('第四十二号样本'));
      expect(scifi.narrative, isNot(contains('苏清婉')));
      expect(scifi.narrative, isNot(contains('裴砚')));
      expect(scifi.storyState, isNotNull);
      expect(scifi.storyState!.location, contains('烛龙号'));
      expect(scifi.storyState!.characters.map((c) => c.name), contains('第四十二号样本'));
      expect(scifi.choices.length, 3);
    });

    test('demo mode evolves narrative, state, and choices across turns 1 to 4', () async {
      final service = AiStoryService(demoChunkDelay: Duration.zero);
      const unconfigured = ApiConfig();

      var branch = ForkBranch(
        id: 'branch_demo_multi',
        novelId: 'sample_storyfork_002',
        chapterIndex: 0,
        chapterTitle: '第一章 铜壶滴漏停在子时',
        title: '长安夜雨 · 连续推演',
        originalExcerpt: '摘录',
        turns: const [],
        updatedAt: DateTime(2026, 12, 1),
      );

      final results = <ParsedStoryResult>[];
      const actions = ['出示鲛绡', '潜入地底暗渠', '偏转水脉引信', '追查天宝旧印'];

      for (var i = 0; i < actions.length; i++) {
        final full = await service
            .streamNextTurn(config: unconfigured, branch: branch, userAction: actions[i])
            .last;
        final parsed = AiStoryService.parseResponse(full);
        expect(parsed.narrative, isNotEmpty);
        expect(parsed.narrative, contains('第 ${i + 1} 幕'));
        expect(parsed.narrative, contains(actions[i]));
        expect(parsed.storyState, isNotNull);
        expect(parsed.choices.length, 3);
        results.add(parsed);

        branch = branch.copyWith(
          turns: [
            ...branch.turns,
            ForkTurn(
              userAction: actions[i],
              narrative: parsed.narrative,
              choices: parsed.choices,
              storyState: parsed.storyState,
              createdAt: DateTime(2026, 12, 1),
            ),
          ],
        );
      }

      // Acts 1, 2, 3 have distinct locations, statuses, and choice sets
      expect(results[0].storyState!.location, isNot(results[1].storyState!.location));
      expect(results[1].storyState!.location, isNot(results[2].storyState!.location));
      expect(results[0].choices, isNot(results[1].choices));
      expect(results[1].choices, isNot(results[2].choices));
      // Act 4 cycles cleanly with distinct turn marker and non-duplicate choices/status
      expect(results[3].narrative, contains('第 4 幕'));
      expect(results[3].storyState!.protagonistStatus, isNot(results[0].storyState!.protagonistStatus));
      expect(results[3].choices, isNot(results[0].choices));
    });

    test('demo mode adapts to local imported novels without xianxia leakage', () async {
      final service = AiStoryService(demoChunkDelay: Duration.zero);
      const unconfigured = ApiConfig();

      var branch = ForkBranch(
        id: 'branch_local_novel',
        novelId: 'imported_custom_999',
        chapterIndex: 2,
        chapterTitle: '第三章 雾都钟楼',
        title: '雾都钟楼 · 分支',
        originalExcerpt: '雾气笼罩钟楼。',
        turns: const [],
        updatedAt: DateTime(2026, 12, 1),
      );

      final parsedTurns = <ParsedStoryResult>[];
      for (final action in const ['推开钟楼铁门', '截获密电手稿', '当众揭发幕后黑手']) {
        final full = await service
            .streamNextTurn(config: unconfigured, branch: branch, userAction: action)
            .last;
        final parsed = AiStoryService.parseResponse(full);
        expect(parsed.narrative, contains('第三章 雾都钟楼'));
        expect(parsed.narrative, contains(action));
        for (final forbidden in const ['青云宗', '苏清婉', '养魂佩', '炼气', '暗绿残玉', '丹霞峰']) {
          expect(parsed.narrative, isNot(contains(forbidden)));
        }
        expect(parsed.storyState, isNotNull);
        expect(parsed.choices.length, 3);
        parsedTurns.add(parsed);

        branch = branch.copyWith(
          turns: [
            ...branch.turns,
            ForkTurn(
              userAction: action,
              narrative: parsed.narrative,
              choices: parsed.choices,
              storyState: parsed.storyState,
              createdAt: DateTime(2026, 12, 1),
            ),
          ],
        );
      }

      expect(parsedTurns[0].storyState!.protagonistStatus, isNot(parsedTurns[1].storyState!.protagonistStatus));
      expect(parsedTurns[1].choices, isNot(parsedTurns[2].choices));
    });
  });

  group('AppController & End-to-End UI Flow', () {
    test('cycles through 3 curated paper themes', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      await ctrl.init();
      expect(ctrl.paperTheme, PaperThemeMode.ricePaper);
      await ctrl.cyclePaperTheme();
      expect(ctrl.paperTheme, PaperThemeMode.parchment);
      await ctrl.cyclePaperTheme();
      expect(ctrl.paperTheme, PaperThemeMode.inkNight);
    });

    testWidgets('navigates bookshelf -> reader -> StoryFork parallel world', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const StoryForkApp());
      await tester.pumpAndSettle();

      // 1. Bookshelf renders with sample hardcover book
      expect(find.text('StoryFork'), findsOneWidget);
      expect(find.text('导入 TXT / EPUB'), findsOneWidget);

      // 2. Tap sample book -> opens immersive reader
      await tester.tap(find.textContaining('青云宗外门').first);
      await tester.pumpAndSettle();
      expect(find.text('穿书介入'), findsOneWidget);

      // 3. Tap "穿书介入" -> opens parallel world fate screen with 3 archetype cards
      await tester.tap(find.text('穿书介入'));
      await tester.pumpAndSettle();
      expect(find.text('硬刚'), findsOneWidget);
      expect(find.text('智取'), findsOneWidget);
      expect(find.text('变数'), findsOneWidget);
    });
  });

  group('TextDecoder', () {
    test('auto-detects legacy Chinese GBK novel bytes without mojibake', () {
      const original = '第一章 凡人修仙传\n韩立推开了七玄门的木门。';
      final gbkBytes = gbk.encode(original);
      final decoded = TextDecoder.decode(gbkBytes);
      expect(decoded.encodingName, 'GBK');
      expect(decoded.text, original);
    });

    test('strips UTF-8 BOM cleanly', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode('序章 风起青萍')];
      final decoded = TextDecoder.decode(bytes);
      expect(decoded.encodingName, 'UTF-8 BOM');
      expect(decoded.text, '序章 风起青萍');
    });

    test('decodes UTF-16 with BOM cleanly', () {
      final bytes = utf16.encode('第二章 秘境开启');
      final decoded = TextDecoder.decode([0xFE, 0xFF, ...bytes]);
      expect(decoded.encodingName, 'UTF-16');
      expect(decoded.text, contains('秘境开启'));
    });
  });

  group('StoryState Dual-Delimiter Protocol', () {
    test('parses narrative, storyState JSON, and 3 choices cleanly', () {
      const raw = '林尘抬手震断丝线。\n---STATE---\n{"protagonistStatus":"炼气四层","location":"演武场","assets":["残玉"],"characters":[{"name":"苏清婉","attitude":"惊疑","affinity":-30,"delta":-20}]}\n---CHOICES---\n1. 揭穿真相\n2. 转身离场\n3. 讹诈丹药';
      final parsed = AiStoryService.parseResponse(raw);
      expect(parsed.narrative, '林尘抬手震断丝线。');
      expect(parsed.storyState, isNotNull);
      expect(parsed.storyState!.protagonistStatus, '炼气四层');
      expect(parsed.storyState!.characters.first.name, '苏清婉');
      expect(parsed.storyState!.characters.first.delta, -20);
      expect(parsed.choices.length, 3);
    });

    test('gracefully ignores malformed STATE json without crashing', () {
      const raw = '正文正常显示。\n---STATE---\n{broken json\n---CHOICES---\n1. 选项一';
      final parsed = AiStoryService.parseResponse(raw);
      expect(parsed.narrative, '正文正常显示。');
      expect(parsed.storyState, isNull);
      expect(parsed.choices.first, '选项一');
    });

    test('hides ---STATE--- block during live streaming', () {
      expect(
        AiStoryService.visibleNarrativeWhileStreaming('精彩正文\n---STATE---\n{"protagonistStatus":"'),
        '精彩正文',
      );
    });
  });

  group('EpubParser', () {
    List<int> buildSyntheticEpub(Map<String, String> entries) {
      final archive = Archive();
      for (final e in entries.entries) {
        final data = utf8.encode(e.value);
        archive.addFile(ArchiveFile(e.key, data.length, data));
      }
      return ZipEncoder().encodeBytes(archive);
    }

    test('parses EPUB 2 metadata, NCX TOC titles, and spine order cleanly', () {
      final bytes = buildSyntheticEpub({
        'META-INF/container.xml': '''
<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''',
        'OEBPS/content.opf': '''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>雪中悍刀行（测试版）</dc:title>
    <dc:creator>烽火戏诸侯</dc:creator>
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="ch1" href="Text/ch1.xhtml" media-type="application/xhtml+xml"/>
    <item id="ch2" href="Text/ch2.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine toc="ncx">
    <itemref idref="ch1"/>
    <itemref idref="ch2"/>
  </spine>
</package>''',
        'OEBPS/toc.ncx': '''
<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <navMap>
    <navPoint id="p1" playOrder="1">
      <navLabel><text>第一章 小二上酒</text></navLabel>
      <content src="Text/ch1.xhtml#top"/>
    </navPoint>
    <navPoint id="p2" playOrder="2">
      <navLabel><text>第二章 北凉世子</text></navLabel>
      <content src="Text/ch2.xhtml"/>
    </navPoint>
  </navMap>
</ncx>''',
        'OEBPS/Text/ch1.xhtml': '''
<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
  <head><title>ch1</title><style>p { color: red; }</style></head>
  <body>
    <h1>第一章 小二上酒</h1>
    <p>江湖是一张珠帘。&nbsp;大人物小人物，是珠子。</p>
    <p>大将军赵楷策马而来&mdash;&mdash;风雪漫天。</p>
  </body>
</html>''',
        'OEBPS/Text/ch2.xhtml': '''
<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
  <body>
    <p>北凉王府门前，铁骑肃立。</p>
  </body>
</html>''',
      });

      final parsed = EpubParser.parse(bytes, fallbackTitle: '回退标题');
      expect(parsed.title, '雪中悍刀行（测试版）');
      expect(parsed.author, '烽火戏诸侯');
      expect(parsed.chapters.length, 2);
      expect(parsed.chapters[0].title, '第一章 小二上酒');
      expect(parsed.chapters[0].content, contains('江湖是一张珠帘'));
      expect(parsed.chapters[0].content, contains('——风雪漫天'));
      expect(parsed.chapters[0].content, isNot(contains('color: red')));
      expect(parsed.chapters[1].title, '第二章 北凉世子');
      expect(parsed.chapters[1].content, '北凉王府门前，铁骑肃立。');
    });

    test('parses EPUB 3 nav.xhtml and falls back cleanly on loose HTML4 tags', () {
      final bytes = buildSyntheticEpub({
        'META-INF/container.xml': '''
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles><rootfile full-path="package.opf"/></rootfiles>
</container>''',
        'package.opf': '''
<package version="3.0" xmlns="http://www.idpf.org/2007/opf">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>诡秘之主</dc:title>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" properties="nav" media-type="application/xhtml+xml"/>
    <item id="c1" href="c1.html" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="nav"/>
    <itemref idref="c1"/>
  </spine>
</package>''',
        'nav.xhtml': '''
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <body>
    <nav epub:type="toc"><ol><li><a href="c1.html">第一章 绯红</a></li></ol></nav>
  </body>
</html>''',
        'c1.html': '<html><body><p>痛！好痛！<br><img src="a.jpg"><p>周明瑞猛地惊醒。</body></html>',
      });

      final parsed = EpubParser.parse(bytes);
      expect(parsed.title, '诡秘之主');
      expect(parsed.chapters.length, 1);
      expect(parsed.chapters.first.title, '第一章 绯红');
      expect(parsed.chapters.first.content, contains('痛！好痛！'));
      expect(parsed.chapters.first.content, contains('周明瑞猛地惊醒'));
    });

    test('throws FormatException on corrupted non-zip bytes', () {
      expect(
        () => EpubParser.parse(utf8.encode('not a real epub')),
        throwsFormatException,
      );
    });
  });

  group('StoryExporter & Export Sheet', () {
    final sampleBranch = ForkBranch(
      id: 'branch_test_1',
      novelId: 'novel_1',
      chapterIndex: 0,
      chapterTitle: '第一章：演武场/退婚风波',
      title: '第一章 · 平行世界',
      originalExcerpt: '【当前章节】苏清婉冷眼看着林尘。',
      updatedAt: DateTime(2026, 11, 27, 10, 30),
      turns: [
        ForkTurn(
          userAction: '直接掀桌子硬刚，当众退婚',
          narrative: '林尘抬手一拍石桌，青石应声碎裂。\n\n满座哗然。',
          choices: const ['追问玉佩来历', '转身离去', '索要补偿'],
          storyState: const StoryState(
            protagonistStatus: '炼气四层 · 气势暴涨',
            location: '青云宗演武场',
            assets: ['养魂残玉', '三品聚气丹'],
            characters: [
              CharacterStatus(name: '苏清婉', attitude: '惊怒交加', affinity: -35, delta: -25),
            ],
          ),
          createdAt: DateTime(2026, 11, 27, 10, 30),
        ),
      ],
    );

    test('exports structured Markdown with RPG state table and excerpt', () {
      final md = StoryExporter.formatBranch(
        branch: sampleBranch,
        format: ExportFormat.markdown,
        novelTitle: '青云宗外门',
      );
      expect(md, contains('# 《青云宗外门》平行世界改写'));
      expect(md, contains('## 当前局势档案'));
      expect(md, contains('| 苏清婉 | 惊怒交加 | -35 | -25 |'));
      expect(md, contains('> 【当前章节】苏清婉冷眼看着林尘。'));
      expect(md, contains('## 第 1 幕：直接掀桌子硬刚，当众退婚'));
      expect(md, contains('林尘抬手一拍石桌'));
    });

    test('exports clean plain text respecting toggle flags', () {
      final txt = StoryExporter.formatBranch(
        branch: sampleBranch,
        format: ExportFormat.plainText,
        novelTitle: '青云宗外门',
        includeExcerpt: false,
        includeStoryState: false,
      );
      expect(txt, contains('《青云宗外门》平行世界改写'));
      expect(txt, contains('第 1 幕：直接掀桌子硬刚，当众退婚'));
      expect(txt, isNot(contains('原著切入锚点')));
      expect(txt, isNot(contains('当前局势档案')));
      expect(txt, isNot(contains('## ')));
    });

    test('sanitizes illegal filename characters cleanly', () {
      final name = StoryExporter.suggestedFileName(
        branch: sampleBranch,
        format: ExportFormat.markdown,
        novelTitle: '青云宗:外门*典藏',
      );
      expect(name.endsWith('.md'), isTrue);
      expect(name, isNot(contains('/')));
      expect(name, isNot(contains(':')));
      expect(name, isNot(contains('*')));
    });

    testWidgets('opens export sheet from StoryForkScreen and toggles formats', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: sampleBranch,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap export icon in AppBar
      await tester.tap(find.byTooltip('导出平行世界 (MD/TXT)'));
      await tester.pumpAndSettle();

      expect(find.text('导出平行世界'), findsOneWidget);
      expect(find.text('保存为 .md'), findsOneWidget);

      // Switch to plain text format
      await tester.tap(find.text('纯文本 TXT'));
      await tester.pumpAndSettle();
      expect(find.text('保存为 .txt'), findsOneWidget);
    });
  });

  group('Responsive iPhone Layout', () {
    testWidgets('BookshelfScreen renders without overflow on 390px iPhone with long model name', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = AppController();
      await controller.init();
      await controller.saveApiConfig(
        const ApiConfig(
          baseUrl: 'https://example.com/v1',
          apiKey: 'sk-test-1234',
          model: 'gemini-3.8-flash-preview-long-name',
        ),
      );

      await tester.pumpWidget(StoryForkApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.text('StoryFork'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Bookshelf Delete Confirmation & Progress Bounds', () {
    testWidgets('requires confirmation before deleting imported novel and cascades branches', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = AppController();
      await controller.init();

      final importedNovel = Novel(
        id: 'novel_imported_delete_test',
        title: '剑来试读本',
        author: '烽火戏诸侯',
        chapters: const [
          Chapter(title: '第一章 惊蛰', content: '小镇少年陈平安。'),
          Chapter(title: '第二章 开山', content: '春风吹过骊珠洞天。'),
        ],
        addedAt: DateTime(2026, 11, 30, 12, 0),
      );
      await controller.addNovel(importedNovel);

      await controller.saveBranch(
        ForkBranch(
          id: 'branch_del_1',
          novelId: importedNovel.id,
          chapterIndex: 0,
          chapterTitle: '第一章 惊蛰',
          title: '分支一',
          originalExcerpt: '摘录一',
          turns: const [],
          updatedAt: DateTime(2026, 11, 30, 12, 1),
        ),
      );
      await controller.saveBranch(
        ForkBranch(
          id: 'branch_del_2',
          novelId: importedNovel.id,
          chapterIndex: 1,
          chapterTitle: '第二章 开山',
          title: '分支二',
          originalExcerpt: '摘录二',
          turns: const [],
          updatedAt: DateTime(2026, 11, 30, 12, 2),
        ),
      );

      await tester.pumpWidget(StoryForkApp(controller: controller));
      await tester.pumpAndSettle();

      final deleteButton = find.byTooltip('移除书籍');
      expect(deleteButton, findsOneWidget);

      await tester.ensureVisible(deleteButton);
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      expect(find.text('移除书籍？'), findsOneWidget);
      expect(find.textContaining('《剑来试读本》'), findsOneWidget);
      expect(
        find.text('同时将永久删除关联的 2 条平行世界存档，此操作无法撤销'),
        findsOneWidget,
      );

      // Cancel keeps both novel and branches
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('移除书籍？'), findsNothing);
      expect(controller.novels.any((n) => n.id == importedNovel.id), isTrue);
      expect(controller.branchesForNovel(importedNovel.id).length, 2);

      // Confirm deletes novel and cascades its branches
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认移除'));
      await tester.pumpAndSettle();

      expect(controller.novels.any((n) => n.id == importedNovel.id), isFalse);
      expect(controller.branchesForNovel(importedNovel.id), isEmpty);
      expect(find.text('已移除《剑来试读本》'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders empty chapters as 0/0章 and clamps out-of-bounds progress across all 3 themes on 390x844', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final themeMode in PaperThemeMode.values) {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();
        await controller.setPaperTheme(themeMode);

        final emptyNovel = Novel(
          id: 'novel_empty_chapters_${themeMode.name}',
          title: '空白卷宗',
          author: '测试作者',
          chapters: const [],
          currentChapterIndex: 0,
          addedAt: DateTime(2026, 11, 30, 12, 0),
        );
        final highIndexNovel = Novel(
          id: 'novel_high_index_${themeMode.name}',
          title: '越界上界卷',
          author: '测试作者',
          chapters: const [
            Chapter(title: '第一章', content: '内容一'),
            Chapter(title: '第二章', content: '内容二'),
          ],
          currentChapterIndex: 99,
          addedAt: DateTime(2026, 11, 30, 12, 1),
        );
        final negativeIndexNovel = Novel(
          id: 'novel_neg_index_${themeMode.name}',
          title: '越界下界卷',
          author: '测试作者',
          chapters: const [
            Chapter(title: '第一章', content: '内容一'),
            Chapter(title: '第二章', content: '内容二'),
            Chapter(title: '第三章', content: '内容三'),
            Chapter(title: '第四章', content: '内容四'),
          ],
          currentChapterIndex: -5,
          addedAt: DateTime(2026, 11, 30, 12, 2),
        );

        await controller.addNovel(emptyNovel);
        await controller.addNovel(highIndexNovel);
        await controller.addNovel(negativeIndexNovel);

        await tester.pumpWidget(StoryForkApp(controller: controller));
        await tester.pumpAndSettle();

        expect(find.text('0/0章'), findsOneWidget);
        expect(find.text('1/0章'), findsNothing);
        expect(find.text('2/2章'), findsOneWidget);
        expect(find.text('1/4章'), findsOneWidget);

        final progressBars = tester.widgetList<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(progressBars.any((bar) => bar.value == 0.0), isTrue);
        expect(progressBars.any((bar) => bar.value == 1.0), isTrue);
        expect(progressBars.any((bar) => bar.value == 0.25), isTrue);
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow or error under theme $themeMode',
        );
      }
    });
  });

  group('StoryForkScreen Streaming Controls & Recovery', () {
    const mockApiConfig = ApiConfig(
      baseUrl: 'https://api.example.com/v1',
      apiKey: 'sk-test-storyfork',
      model: 'gemini-3.8-flash-preview-long-name',
    );

    ForkBranch createBranch({List<ForkTurn> turns = const []}) {
      return ForkBranch(
        id: 'branch_ctrl_test',
        novelId: 'novel_ctrl_test',
        chapterIndex: 0,
        chapterTitle: '第一章：演武场风波',
        title: '第一章 · 平行世界',
        originalExcerpt: '【当前章节】苏清婉冷眼看着林尘。',
        turns: turns,
        updatedAt: DateTime(2026, 11, 30, 12, 0),
      );
    }

    testWidgets('stops streaming immediately, cancels stream, and restores user action', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();
      await controller.saveApiConfig(mockApiConfig);

      final sseController = StreamController<List<int>>();
      var streamCancelled = false;
      sseController.onCancel = () {
        streamCancelled = true;
      };
      addTearDown(() async {
        if (!sseController.isClosed) {
          await sseController.close();
        }
      });

      final service = AiStoryService(
        clientFactory: () => _MockHttpClient((_) async {
          sseController.add(
            utf8.encode('data: {"choices":[{"delta":{"content":"林尘缓缓拔剑，寒光骤现"}}]}\n'),
          );
          return http.StreamedResponse(sseController.stream, 200);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: createBranch(),
            aiService: service,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '直接掀桌子硬刚');
      await tester.tap(find.byIcon(Icons.bolt_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('林尘缓缓拔剑，寒光骤现'), findsOneWidget);
      expect(find.byTooltip('停止生成'), findsOneWidget);
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

      await tester.tap(find.byTooltip('停止生成'));
      await tester.pumpAndSettle();

      expect(find.text('已停止本次推演'), findsOneWidget);
      expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
      expect(find.text('平行世界 · 偏离 0 幕'), findsOneWidget);

      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller?.text, '直接掀桌子硬刚');

      // Subsequent chunks after stop are ignored and trigger underlying stream cancel.
      sseController.add(
        utf8.encode('data: {"choices":[{"delta":{"content":"不该出现的后续文本"}}]}\n'),
      );
      await tester.pumpAndSettle();
      expect(streamCancelled, isTrue);
      expect(find.textContaining('不该出现的后续文本'), findsNothing);
      expect(find.text('平行世界 · 偏离 0 幕'), findsOneWidget);
    });

    testWidgets('shows error card with retry on HTTP 500 and persists turn after retry succeeds', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();
      await controller.saveApiConfig(mockApiConfig);

      var attempt = 0;
      _MockHttpClient? lastClient;
      final service = AiStoryService(
        clientFactory: () {
          lastClient = _MockHttpClient((_) async {
            attempt += 1;
            if (attempt == 1) {
              return http.StreamedResponse(
                Stream.value(utf8.encode('Internal Server Error')),
                500,
              );
            }
            final c = StreamController<List<int>>();
            c.add(
              utf8.encode(
                'data: {"choices":[{"delta":{"content":"林尘反手一剑震退众人。\\n---CHOICES---\\n1. 追击\\n2. 撤退\\n3. 谈判"}}]}\n',
              ),
            );
            c.add(utf8.encode('data: [DONE]\n'));
            c.close();
            return http.StreamedResponse(c.stream, 200);
          });
          return lastClient!;
        },
      );

      final branch = createBranch();
      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.ricePaper),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: branch,
            aiService: service,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '反手拔剑破局');
      await tester.tap(find.byIcon(Icons.bolt_rounded));
      await tester.pumpAndSettle();

      expect(attempt, 1);
      expect(find.textContaining('500'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('检查配置'), findsOneWidget);

      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller?.text, '反手拔剑破局');

      await tester.ensureVisible(find.text('重试'));
      await tester.tap(find.text('重试'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(attempt, 2);
      expect(lastClient?.closed, isTrue, reason: 'streamNextTurn did not finish!');
      final saved = controller.branches.firstWhere((b) => b.id == branch.id);
      expect(saved.turns.length, 1);
      expect(saved.turns.first.userAction, '反手拔剑破局');
      expect(saved.turns.first.narrative, '林尘反手一剑震退众人。');

      expect(find.text('林尘反手一剑震退众人。'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
      expect(find.text('平行世界 · 偏离 1 幕'), findsOneWidget);
    });

    testWidgets('regenerates latest turn using original userAction and replaces persisted latest turn', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();
      await controller.saveApiConfig(mockApiConfig);

      final initialBranch = createBranch(
        turns: [
          ForkTurn(
            userAction: '直接掀桌子硬刚，当众退婚',
            narrative: '旧版剧情：青石案应声而裂。',
            choices: const ['追问玉佩来历', '转身离去', '索要补偿'],
            createdAt: DateTime(2026, 11, 30, 12, 0),
          ),
        ],
      );
      await controller.saveBranch(initialBranch);

      String? capturedRequestBody;
      final service = AiStoryService(
        clientFactory: () => _MockHttpClient((request) async {
          if (request is http.Request) {
            capturedRequestBody = request.body;
          }
          return http.StreamedResponse(
            Stream.fromIterable([
              utf8.encode(
                'data: {"choices":[{"delta":{"content":"新版剧情：林尘一掌拍碎玉案，全场鸦雀无声。\\n---CHOICES---\\n1. 乘胜追击\\n2. 收手离场\\n3. 索要补偿"}}]}\n',
              ),
              utf8.encode('data: [DONE]\n'),
            ]),
            200,
          );
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: StoryForkTheme.build(PaperThemeMode.parchment),
          home: StoryForkScreen(
            controller: controller,
            initialBranch: initialBranch,
            aiService: service,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('旧版剧情：青石案应声而裂。'), findsOneWidget);
      expect(find.text('重新推演'), findsOneWidget);

      await tester.ensureVisible(find.text('重新推演'));
      await tester.tap(find.text('重新推演'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(capturedRequestBody, isNotNull);
      expect(capturedRequestBody, contains('直接掀桌子硬刚，当众退婚'));
      expect(capturedRequestBody, isNot(contains('旧版剧情：青石案应声而裂。')));

      expect(find.text('新版剧情：林尘一掌拍碎玉案，全场鸦雀无声。'), findsOneWidget);
      expect(find.text('旧版剧情：青石案应声而裂。'), findsNothing);
      expect(find.text('平行世界 · 偏离 1 幕'), findsOneWidget);

      final saved = controller.branches.firstWhere((b) => b.id == initialBranch.id);
      expect(saved.turns.length, 1);
      expect(saved.turns.first.userAction, '直接掀桌子硬刚，当众退婚');
      expect(saved.turns.first.narrative, '新版剧情：林尘一掌拍碎玉案，全场鸦雀无声。');
    });

    testWidgets('renders error card and regenerate button with zero overflow on 390x844 across all 3 themes', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final themeMode in PaperThemeMode.values) {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();
        await controller.saveApiConfig(mockApiConfig);
        while (controller.paperTheme != themeMode) {
          await controller.cyclePaperTheme();
        }

        final branch = createBranch(
          turns: [
            ForkTurn(
              userAction: '直接掀桌子硬刚，当众退婚',
              narrative: '林尘抬手拍碎石桌，满座哗然。',
              choices: const ['追问玉佩来历', '转身离去', '索要补偿'],
              createdAt: DateTime(2026, 11, 30, 12, 0),
            ),
          ],
        );

        final service = AiStoryService(
          clientFactory: () => _MockHttpClient((_) async {
            return http.StreamedResponse(
              Stream.value(utf8.encode('Upstream gateway timeout 504')),
              504,
            );
          }),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: StoryForkTheme.build(themeMode),
            home: StoryForkScreen(
              controller: controller,
              initialBranch: branch,
              aiService: service,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '继续追问真相');
        await tester.tap(find.byIcon(Icons.bolt_rounded));
        await tester.pumpAndSettle();

        expect(find.text('平行世界 · 偏离 1 幕'), findsOneWidget);
        expect(find.text('由此分叉'), findsOneWidget);
        expect(find.text('一键复制 Markdown'), findsOneWidget);
        expect(find.text('重新推演'), findsOneWidget);
        expect(find.text('重试'), findsOneWidget);
        expect(find.text('检查配置'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Overflow or error under theme $themeMode');
      }
    });

    testWidgets('renders zero overflow with StoryStateHud and 336px keyboard insets across all 3 themes on 390x844 and 375x667', (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const fullState = StoryState(
        protagonistStatus: '炼气五层 · 杀意沸腾',
        location: '青云宗演武场高台',
        assets: ['养魂残玉', '三品聚气丹', '断岳古剑'],
        characters: [
          CharacterStatus(name: '苏清婉', attitude: '惊怒交加', affinity: -35, delta: -25),
          CharacterStatus(name: '宗门长老', attitude: '暗中审视', affinity: 15, delta: 10),
        ],
      );

      final branchWithHud = createBranch(
        turns: [
          ForkTurn(
            userAction: '直接掀桌子硬刚，当众退婚',
            narrative: '林尘抬手拍碎青石案，剑气纵横三丈，演武场鸦雀无声。',
            choices: const ['追问玉佩来历', '转身离去', '索要丹药补偿'],
            storyState: fullState,
            createdAt: DateTime(2026, 12, 1, 10, 0),
          ),
        ],
      );

      for (final viewport in const [Size(390, 844), Size(375, 667)]) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;

        for (final themeMode in PaperThemeMode.values) {
          SharedPreferences.setMockInitialValues({});
          final controller = AppController();
          await controller.init();
          await controller.setPaperTheme(themeMode);

          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: StoryForkTheme.build(themeMode),
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    viewInsets: const EdgeInsets.only(bottom: 336),
                  ),
                  child: StoryForkScreen(
                    controller: controller,
                    initialBranch: branchWithHud,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('⚡ 实时局势'), findsNothing);
          expect(find.text('命运抉择 · 3 项'), findsNothing);
          expect(find.text('硬刚'), findsNothing);
          expect(find.text('智取'), findsNothing);
          expect(find.text('变数'), findsNothing);
          expect(find.byType(TextField), findsOneWidget);
          expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow or error on $viewport under theme $themeMode with keyboard open',
          );
        }
      }
    });

    testWidgets('toggles fate choice cards collapse and expand cleanly on 390x844 across all 3 themes', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final themeMode in PaperThemeMode.values) {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();
        await controller.setPaperTheme(themeMode);

        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: StoryForkTheme.build(themeMode),
            home: StoryForkScreen(
              controller: controller,
              initialBranch: createBranch(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default expanded
        expect(find.text('命运抉择 · 3 项'), findsOneWidget);
        expect(find.byTooltip('收起命运卡'), findsOneWidget);
        expect(find.text('硬刚'), findsOneWidget);
        expect(find.text('智取'), findsOneWidget);
        expect(find.text('变数'), findsOneWidget);

        // Collapse
        await tester.tap(find.byTooltip('收起命运卡'));
        await tester.pumpAndSettle();
        expect(find.text('命运抉择 · 3 项'), findsOneWidget);
        expect(find.byTooltip('展开命运卡'), findsOneWidget);
        expect(find.text('硬刚'), findsNothing);
        expect(find.text('智取'), findsNothing);
        expect(find.text('变数'), findsNothing);
        expect(find.byType(TextField), findsOneWidget);

        // Expand again
        await tester.tap(find.byTooltip('展开命运卡'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('收起命运卡'), findsOneWidget);
        expect(find.text('硬刚'), findsOneWidget);
        expect(find.text('智取'), findsOneWidget);
        expect(find.text('变数'), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow or error toggling fate cards under theme $themeMode',
        );
      }
    });

    testWidgets('auto-scrolls to latest turn when opening a multi-turn branch', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      final multiTurnBranch = createBranch(
        turns: List.generate(
          6,
          (i) => ForkTurn(
            userAction: '第 ${i + 1} 幕行动：强行破阵而出',
            narrative: List.filled(
              4,
              '第 ${i + 1} 幕剧情推进：剑气如虹，青云宗山门震动，漫天灵雾翻涌不息。',
            ).join('\n'),
            choices: const ['继续追击', '暗中布局', '抢夺异宝'],
            createdAt: DateTime(2026, 12, 1, 10, i),
          ),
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

      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(scrollable.position.pixels, greaterThan(0));
      expect(find.textContaining('第 6 幕剧情推进'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ApiSettingsSheet', () {
    Future<void> openSheet(
      WidgetTester tester, {
      required AppController controller,
      required PaperThemeMode themeMode,
      AiStoryService? aiService,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: StoryForkTheme.build(themeMode),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showApiSettingsSheet(
                    context,
                    controller,
                    aiService: aiService,
                  ),
                  child: const Text('打开配置'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开配置'));
      await tester.pumpAndSettle();
    }

    testWidgets('clears residual ollama key when switching to cloud preset, fills persona presets, and clears key back to demo mode', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.init();

      await openSheet(
        tester,
        controller: controller,
        themeMode: PaperThemeMode.ricePaper,
      );

      // 1. Tap 本地 Ollama -> sets apiKey to 'ollama'
      await tester.tap(find.text('本地 Ollama'));
      await tester.pumpAndSettle();

      TextField apiKeyField() => tester.widget<TextField>(
            find.byWidgetPredicate(
              (w) => w is TextField && w.decoration?.labelText == 'API Key',
            ),
          );
      TextField personaField() => tester.widget<TextField>(
            find.byWidgetPredicate(
              (w) => w is TextField && (w.decoration?.labelText?.startsWith('穿书人设') ?? false),
            ),
          );

      expect(apiKeyField().controller!.text, 'ollama');
      expect(find.text('清空 Key（切回演示模式）'), findsOneWidget);

      // 2. Tap DeepSeek -> residual 'ollama' key is automatically cleared
      await tester.tap(find.text('DeepSeek'));
      await tester.pumpAndSettle();
      expect(apiKeyField().controller!.text, isEmpty);
      expect(find.text('清空 Key（切回演示模式）'), findsNothing);

      // 3. Enter a real key, switch to OpenAI -> real key is preserved
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'API Key',
        ),
        'sk-real-key-999',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OpenAI'));
      await tester.pumpAndSettle();
      expect(apiKeyField().controller!.text, 'sk-real-key-999');
      expect(find.text('清空 Key（切回演示模式）'), findsOneWidget);

      // 4. Tap persona preset -> fills full persona text
      await tester.ensureVisible(find.text('腹黑谋士'));
      await tester.tap(find.text('腹黑谋士'));
      await tester.pumpAndSettle();
      expect(personaField().controller!.text, contains('深谙权谋'));

      // 5. Tap 清空 Key（切回演示模式） -> clears key & shows hint, then save persists demo mode + persona
      await tester.ensureVisible(find.text('清空 Key（切回演示模式）'));
      await tester.tap(find.text('清空 Key（切回演示模式）'));
      await tester.pumpAndSettle();
      expect(apiKeyField().controller!.text, isEmpty);
      expect(find.textContaining('已清空 API Key'), findsOneWidget);

      await tester.ensureVisible(find.text('保存并启用'));
      await tester.tap(find.text('保存并启用'));
      await tester.pumpAndSettle();

      expect(controller.apiConfig.apiKey, isEmpty);
      expect(controller.apiConfig.readerPersona, contains('深谙权谋'));
      expect(find.text('模型配置已保存在本机'), findsOneWidget);
    });

    testWidgets('shows test connection success/failure feedback with high-contrast dark colors and zero overflow on 390x844 across all 3 themes', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final themeMode in PaperThemeMode.values) {
        SharedPreferences.setMockInitialValues({});
        final controller = AppController();
        await controller.init();
        await controller.saveApiConfig(
          const ApiConfig(
            baseUrl: 'https://api.deepseek.com/v1',
            apiKey: 'sk-test-token',
            model: 'deepseek-chat',
            readerPersona: '冷静观察者',
          ),
        );
        while (controller.paperTheme != themeMode) {
          await controller.cyclePaperTheme();
        }

        // Success case
        final successService = AiStoryService(
          clientFactory: () => _MockHttpClient((_) async {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  jsonEncode({
                    'choices': [
                      {
                        'message': {'content': 'OK'},
                      },
                    ],
                  }),
                ),
              ),
              200,
            );
          }),
        );

        await openSheet(
          tester,
          controller: controller,
          themeMode: themeMode,
          aiService: successService,
        );

        await tester.ensureVisible(find.text('测试连接'));
        await tester.tap(find.text('测试连接'));
        await tester.pumpAndSettle();

        final successFinder = find.textContaining('连接成功');
        expect(successFinder, findsOneWidget);
        if (themeMode.isDark) {
          final successText = tester.widget<Text>(successFinder);
          expect(successText.style?.color, const Color(0xFF81C784));
        }
        expect(tester.takeException(), isNull, reason: 'Success overflow under $themeMode');

        // Close sheet before failure case
        Navigator.of(tester.element(find.text('模型引擎配置 (BYOK)'))).pop();
        await tester.pumpAndSettle();

        // Failure case
        final failureService = AiStoryService(
          clientFactory: () => _MockHttpClient((_) async {
            return http.StreamedResponse(
              Stream.value(utf8.encode('Unauthorized 401')),
              401,
            );
          }),
        );

        await openSheet(
          tester,
          controller: controller,
          themeMode: themeMode,
          aiService: failureService,
        );

        await tester.ensureVisible(find.text('测试连接'));
        await tester.tap(find.text('测试连接'));
        await tester.pumpAndSettle();

        final errorFinder = find.textContaining('401');
        expect(errorFinder, findsOneWidget);
        if (themeMode.isDark) {
          final errorText = tester.widget<Text>(errorFinder);
          expect(errorText.style?.color, const Color(0xFFFF8A80));
        }
        expect(tester.takeException(), isNull, reason: 'Failure overflow under $themeMode');
      }
    });
  });

  group('Web PWA Manifest & Index', () {
    test('web/manifest.json uses StoryFork branding and rice-paper/cinnabar palette', () {
      final raw = File('web/manifest.json').readAsStringSync();
      expect(raw, isNot(contains('A new Flutter project.')));
      expect(raw, isNot(contains('#0175C2')));

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['name'], 'StoryFork · 开源穿书阅读器');
      expect(decoded['short_name'], 'StoryFork');
      expect(decoded['description'], isA<String>());
      expect((decoded['description'] as String).trim(), isNotEmpty);
      expect(decoded['background_color'], '#F7F4EE');
      expect(decoded['theme_color'], '#C25127');
      expect(decoded['display'], 'standalone');
      expect(decoded['start_url'], '.');
      expect(decoded['icons'], isA<List>());
      expect((decoded['icons'] as List), isNotEmpty);
    });

    test('web/index.html enables viewport-fit=cover, iOS PWA meta tags, and Flutter bootstrap', () {
      final html = File('web/index.html').readAsStringSync();
      expect(html, contains('<html lang="zh-CN">'));
      expect(html, isNot(contains('A new Flutter project.')));
      expect(html, contains('viewport-fit=cover'));
      expect(html, contains('name="apple-mobile-web-app-capable" content="yes"'));
      expect(html, contains('name="apple-mobile-web-app-status-bar-style" content="black-translucent"'));
      expect(html, contains('name="apple-mobile-web-app-title" content="StoryFork"'));
      expect(html, contains('#F7F4EE'));
      expect(html, contains('#121316'));
      expect(html, contains(r'<base href="$FLUTTER_BASE_HREF">'));
      expect(html, contains('flutter_bootstrap.js'));
    });
  });
}

class _MockHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request) _handler;
  bool closed = false;

  _MockHttpClient(this._handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _handler(request);

  @override
  void close() {
    closed = true;
    super.close();
  }
}
