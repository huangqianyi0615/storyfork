import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storyfork/models/story_models.dart';
import 'package:storyfork/services/chapter_parser.dart';
import 'package:storyfork/services/epub_parser.dart';
import 'package:storyfork/services/story_exporter.dart';
import 'package:storyfork/services/text_decoder.dart';

void main() {
  group('TextDecoder -> ChapterParser -> StoryExporter 串联集成单测', () {
    List<int> buildDirtyUtf8BomBytes(String text) {
      return <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(text)];
    }

    test('UTF-8 BOM 与 NUL 脏字节文本经清洗解码后正确拆章并估算阅读耗时', () {
      final rawText = [
        '序章 墨雨初临\u0000\r\n',
        '  江南梅雨连绵，青石巷尽头传来一阵急促的马蹄声。\uFEFF\r\n\r\n\r\n\r\n\r\n',
        '第一章 演武场退婚\r',
        '演武场上旌旗猎猎，\u0000众目睽睽之下，一纸退婚书被掷于青砖之上。',
        '少年抬眸，神色平静，袖中指节却已微微发白。\r\n\r\n',
        '第二章 暗阁密约\r\n',
        List.filled(500, '剑').join(),
      ].join('\n');

      final decoded = TextDecoder.decode(buildDirtyUtf8BomBytes(rawText));
      expect(decoded.encodingName, 'UTF-8 BOM');

      final sanitized = TextDecoder.sanitizeNovelText(decoded.text);
      expect(sanitized.contains('\u0000'), isFalse);
      expect(sanitized.contains('\uFEFF'), isFalse);
      expect(sanitized.contains('\r'), isFalse);
      expect(sanitized.contains('\n\n\n\n'), isFalse);

      final chapters = ChapterParser.parse(sanitized);
      expect(chapters, hasLength(3));
      expect(chapters[0].title, '序章 墨雨初临');
      expect(chapters[1].title, '第一章 演武场退婚');
      expect(chapters[2].title, '第二章 暗阁密约');
      expect(chapters[0].content, contains('江南梅雨连绵'));
      expect(chapters[1].content, contains('演武场上旌旗猎猎'));

      // 前两章不足 450 非空白字 -> 向上取整为 1 分钟；第三章 500 字 -> 2 分钟
      expect(ChapterParser.estimateReadingMinutes(chapters[0].content), 1);
      expect(ChapterParser.estimateReadingMinutes(chapters[1].content), 1);
      expect(ChapterParser.estimateReadingMinutes(chapters[2].content), 2);
    });

    test('拆分章节构造 ForkBranch 后 Markdown/TXT 导出与指标徽章保持一致', () {
      const rawText = '第一章 演武场退婚\u0000\r\n'
          '青砖之上，退婚书墨迹未干，围观族人议论纷纷。\r\n\r\n'
          '第二章 藏经阁异变\r\n'
          '子时将近，藏经阁顶层忽然亮起一抹幽蓝微光，石壁暗纹缓缓苏醒。\r\n';

      final decoded = TextDecoder.decode(buildDirtyUtf8BomBytes(rawText));
      final sanitized = TextDecoder.sanitizeNovelText(decoded.text);
      final chapters = ChapterParser.parse(sanitized);
      expect(chapters, hasLength(2));

      final novel = Novel(
        id: 'novel_smoke_01',
        title: '青崖剑录',
        author: '山海客',
        chapters: chapters,
        addedAt: DateTime(2026, 11, 30, 0, 10),
      );

      final excerpt = ChapterParser.buildContextExcerpt(novel, 1);
      expect(excerpt, contains('【上一章尾声：第一章 演武场退婚】'));
      expect(excerpt, contains('【当前章节：第二章 藏经阁异变】'));

      final turn1Narrative = '我抢先一步按住石壁机关，借着微光记下残缺剑诀。';
      final turn2Narrative = '林清霜推门而入，见我神色镇定，反手合上木门低声询问来意。';

      final branch = ForkBranch(
        id: 'branch_smoke_01',
        novelId: novel.id,
        chapterIndex: 1,
        chapterTitle: chapters[1].title,
        title: '先手夺诀线',
        originalExcerpt: excerpt,
        updatedAt: DateTime(2026, 11, 30, 0, 20),
        turns: [
          ForkTurn(
            userAction: '抢先触碰石壁暗纹',
            narrative: turn1Narrative,
            choices: const ['继续破译残篇', '熄灯隐匿身形'],
            storyState: const StoryState(
              protagonistStatus: '初得残篇',
              location: '藏经阁顶层',
              assets: ['残缺剑诀拓片'],
              characters: [
                CharacterStatus(
                  name: '林清霜',
                  attitude: '警觉',
                  affinity: 15,
                  delta: 5,
                ),
              ],
            ),
            createdAt: DateTime(2026, 11, 30, 0, 15),
          ),
          ForkTurn(
            userAction: '坦然亮出拓片结盟',
            narrative: turn2Narrative,
            choices: const ['共探阁底密室', '   ', '约定三日后演武场见'],
            storyState: const StoryState(
              protagonistStatus: '结成暗盟',
              location: '藏经阁顶层',
              assets: ['残缺剑诀拓片', '青玉令牌'],
              characters: [
                CharacterStatus(
                  name: '林清霜',
                  attitude: '信任',
                  affinity: 40,
                  delta: 25,
                ),
                CharacterStatus(
                  name: '守阁长老',
                  attitude: '暗中观察',
                  affinity: 0,
                  delta: 0,
                ),
              ],
            ),
            createdAt: DateTime(2026, 11, 30, 0, 20),
          ),
        ],
      );

      final metrics = StoryExporter.computeBranchMetrics(branch);
      final expectedChars =
          turn1Narrative.runes.length + turn2Narrative.runes.length;
      expect(metrics.turnCount, 2);
      expect(metrics.totalChars, expectedChars);
      expect(metrics.estimatedReadingMinutes, 1);
      expect(metrics.characterCount, 2);
      expect(metrics.choiceCount, 4);

      final badge = StoryExporter.formatMetricsBadge(branch);
      expect(
        badge,
        '${metrics.turnCount} 幕 · ${metrics.totalChars} 字 · 约 ${metrics.estimatedReadingMinutes} 分钟',
      );

      final markdown = StoryExporter.formatBranch(
        branch: branch,
        format: ExportFormat.markdown,
        novelTitle: novel.title,
        novelAuthor: novel.author,
        originalChapter: chapters[1],
        includeExcerpt: true,
        includeOriginalChapter: true,
        includeStoryState: true,
        includeTurnStates: true,
        includeChoices: true,
      );
      expect(markdown, contains('# 《青崖剑录》平行世界改写'));
      expect(markdown, contains('## 原著章节原文：第二章 藏经阁异变'));
      expect(markdown, contains('## 原著切入锚点'));
      expect(markdown, contains('## 第 1 幕：抢先触碰石壁暗纹'));
      expect(markdown, contains('## 第 2 幕：坦然亮出拓片结盟'));
      expect(markdown, contains('| 林清霜 | 信任 | 40 | +25 |'));
      expect(markdown, contains('- 选项 1：共探阁底密室'));

      final plainText = StoryExporter.formatBranch(
        branch: branch,
        format: ExportFormat.plainText,
        novelTitle: novel.title,
        novelAuthor: novel.author,
        originalChapter: chapters[1],
        includeExcerpt: true,
        includeOriginalChapter: true,
        includeStoryState: true,
        includeTurnStates: true,
        includeChoices: true,
      );
      expect(plainText, contains('《青崖剑录》平行世界改写'));
      expect(plainText, contains('【原著章节原文：第二章 藏经阁异变】'));
      expect(plainText, contains('【原著切入锚点】'));
      expect(plainText, contains('第 1 幕：抢先触碰石壁暗纹'));
      expect(plainText, contains('第 2 幕：坦然亮出拓片结盟'));
      expect(plainText, contains('林清霜[信任 · 好感40 (+25)]'));
      expect(plainText, isNot(contains('# 《青崖剑录》')));
    });

    test('零推演幕数分支串联导出与指标徽章无异常', () {
      const rawText = '第一章 初入山门\r\n山风拂面，钟声悠扬。';
      final decoded = TextDecoder.decode(buildDirtyUtf8BomBytes(rawText));
      final chapters = ChapterParser.parse(
        TextDecoder.sanitizeNovelText(decoded.text),
      );

      final emptyBranch = ForkBranch(
        id: 'branch_empty',
        novelId: 'novel_empty',
        chapterIndex: 0,
        chapterTitle: chapters.first.title,
        title: '空白平行线',
        originalExcerpt: chapters.first.content,
        turns: const [],
        updatedAt: DateTime(2026, 11, 30, 0, 25),
      );

      final metrics = StoryExporter.computeBranchMetrics(emptyBranch);
      expect(
        metrics,
        const BranchExportMetrics(
          turnCount: 0,
          totalChars: 0,
          estimatedReadingMinutes: 0,
          characterCount: 0,
          choiceCount: 0,
        ),
      );
      expect(StoryExporter.formatMetricsBadge(emptyBranch), '0 幕 · 暂无推演');

      final md = StoryExporter.formatBranch(
        branch: emptyBranch,
        format: ExportFormat.markdown,
        novelTitle: '山门行',
      );
      final txt = StoryExporter.formatBranch(
        branch: emptyBranch,
        format: ExportFormat.plainText,
        novelTitle: '山门行',
      );
      expect(md, contains('*尚未开始平行世界推演*'));
      expect(txt, contains('尚未开始平行世界推演'));
    });

    test('无章节标题长文本经清洗与兜底分块后可正常串联导出', () {
      final paraA = '${List.filled(60, '甲').join()}\u0000\r\n';
      final paraB = '${List.filled(60, '乙').join()}\r\n';
      final paraC = '${List.filled(60, '丙').join()}\r\n';
      final rawBytes = buildDirtyUtf8BomBytes('$paraA\n$paraB\n$paraC');

      final decoded = TextDecoder.decode(rawBytes);
      final sanitized = TextDecoder.sanitizeNovelText(decoded.text);
      final chunks = ChapterParser.parse(sanitized, fallbackChunkSize: 100);

      expect(chunks.length, greaterThanOrEqualTo(2));
      expect(chunks.first.title, '第 1 节');

      final branch = ForkBranch(
        id: 'branch_chunked',
        novelId: 'novel_chunked',
        chapterIndex: 0,
        chapterTitle: chunks.first.title,
        title: '分块测试线',
        originalExcerpt: chunks.first.content,
        turns: [
          ForkTurn(
            userAction: '顺着暗河前行',
            narrative: '暗河水声渐响，前方隐约透出一线天光。',
            choices: const ['涉水而出'],
            createdAt: DateTime(2026, 11, 30, 0, 30),
          ),
        ],
        updatedAt: DateTime(2026, 11, 30, 0, 30),
      );

      final mdName = StoryExporter.suggestedFileName(
        branch: branch,
        format: ExportFormat.markdown,
        novelTitle: '暗河纪事',
      );
      final txtName = StoryExporter.suggestedFileName(
        branch: branch,
        format: ExportFormat.plainText,
        novelTitle: '暗河纪事',
      );
      expect(mdName, endsWith('.md'));
      expect(txtName, endsWith('.txt'));

      final metrics = StoryExporter.computeBranchMetrics(branch);
      expect(metrics.turnCount, 1);
      expect(metrics.choiceCount, 1);
      expect(StoryExporter.formatMetricsBadge(branch), contains('1 幕'));
    });
  });

  group('EpubParser 健壮性与文本纯净度回归单测', () {
    List<int> buildEpubBytes(Map<String, String> files) {
      final archive = Archive();
      for (final entry in files.entries) {
        final data = utf8.encode(entry.value);
        archive.addFile(ArchiveFile(entry.key, data.length, data));
      }
      return ZipEncoder().encode(archive);
    }

    const containerXml = '''
<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
''';

    test('畸形 OPF XML 抛出中文 FormatException 而非 XmlException', () {
      final bytes = buildEpubBytes({
        'META-INF/container.xml': containerXml,
        'OEBPS/content.opf': '<package><metadata><dc:title>断章</metadata>',
      });

      expect(
        () => EpubParser.parse(bytes),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('EPUB 包清单（OPF）格式损坏，无法解析'),
          ),
        ),
      );
    });

    test('松散 HTML4 章节在无 TOC 时保留 h1 标题并去除正文重复首行', () {
      const opf = '''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>松散古籍</dc:title>
    <dc:creator>无名氏</dc:creator>
  </metadata>
  <manifest>
    <item id="ch1" href="ch1.html" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="ch1"/>
  </spine>
</package>
''';
      // 故意使用未闭合的 <meta> 与 <br> 触发 HTML4 兜底分支
      const looseHtml4 = '''
<html>
<head><meta charset="utf-8"><title>备用标题</title></head>
<body>
<h1>第一章 风起青萍</h1>
<p>夜色沉沉，<br>檐角铜铃微响。</p>
</body>
</html>
''';

      final parsed = EpubParser.parse(
        buildEpubBytes({
          'META-INF/container.xml': containerXml,
          'OEBPS/content.opf': opf,
          'OEBPS/ch1.html': looseHtml4,
        }),
      );

      expect(parsed.chapters, hasLength(1));
      expect(parsed.chapters.first.title, '第一章 风起青萍');
      expect(parsed.chapters.first.content, '夜色沉沉，\n\n檐角铜铃微响。');
    });

    test('数字字符实体正确解码且 &amp;lt; 不被二次反转义', () {
      const opf = '''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>实体测试录</dc:title>
  </metadata>
  <manifest>
    <item id="ch1" href="ch1.html" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="ch1"/>
  </spine>
</package>
''';
      // 未闭合的 <br> 走 HTML4 兜底解码分支，同时覆盖十进制、十六进制与 &amp;lt;
      const htmlWithEntities = '''
<html>
<body>
<h1>第二章 密信</h1>
<p>&#x3000;&#8220;剑气&#x2014;如虹&#8221;<br>字面符号：&amp;lt;密令&amp;gt;；非法码点：&#99999999;</p>
</body>
</html>
''';

      final parsed = EpubParser.parse(
        buildEpubBytes({
          'META-INF/container.xml': containerXml,
          'OEBPS/content.opf': opf,
          'OEBPS/ch1.html': htmlWithEntities,
        }),
      );

      expect(parsed.chapters, hasLength(1));
      expect(parsed.chapters.first.title, '第二章 密信');
      expect(parsed.chapters.first.content, contains('“剑气—如虹”'));
      expect(parsed.chapters.first.content, contains('字面符号：&lt;密令&gt;'));
      expect(parsed.chapters.first.content, isNot(contains('<密令>')));
    });

    test('ruby 注音标签正确剥离 rt 与 rp 仅保留正文', () {
      const opf = '''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>青云志</dc:title>
  </metadata>
  <manifest>
    <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="ch1"/>
  </spine>
</package>
''';
      const rubyXhtml = '''
<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
<body>
<h1>初入山门</h1>
<p>少年仰望<ruby>青云宗<rp>(</rp><rt>qīng yún zōng</rt><rp>)</rp></ruby>山门，心潮澎湃。</p>
</body>
</html>
''';

      final parsed = EpubParser.parse(
        buildEpubBytes({
          'META-INF/container.xml': containerXml,
          'OEBPS/content.opf': opf,
          'OEBPS/ch1.xhtml': rubyXhtml,
        }),
      );

      expect(parsed.chapters, hasLength(1));
      expect(parsed.chapters.first.content, '少年仰望青云宗山门，心潮澎湃。');
      expect(parsed.chapters.first.content, isNot(contains('qīng')));
      expect(parsed.chapters.first.content, isNot(contains('(')));
    });

    test('大小写不一致的 nav.XHTML 在 spine 中被正确跳过', () {
      const opf = '''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>目录过滤测试</dc:title>
  </metadata>
  <manifest>
    <item id="nav_doc" href="nav.XHTML" media-type="application/xhtml+xml" properties="nav"/>
    <item id="nav_upper_dup" href="NAV.xhtml" media-type="application/xhtml+xml"/>
    <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="nav_upper_dup"/>
    <itemref idref="ch1"/>
  </spine>
</package>
''';
      const navXhtml = '''
<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<body>
  <nav epub:type="toc">
    <ol>
      <li><a href="ch1.xhtml">目录映射第一章</a></li>
    </ol>
  </nav>
</body>
</html>
''';
      const ch1Xhtml = '''
<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
<body>
  <p>正文第一段，不应混入导航目录页。</p>
</body>
</html>
''';

      final parsed = EpubParser.parse(
        buildEpubBytes({
          'META-INF/container.xml': containerXml,
          'OEBPS/content.opf': opf,
          'OEBPS/nav.XHTML': navXhtml,
          'OEBPS/ch1.xhtml': ch1Xhtml,
        }),
      );

      expect(parsed.chapters, hasLength(1));
      expect(parsed.chapters.first.title, '目录映射第一章');
      expect(parsed.chapters.first.content, '正文第一段，不应混入导航目录页。');
    });
  });
}
