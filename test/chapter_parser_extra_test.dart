import 'package:flutter_test/flutter_test.dart';
import 'package:storyfork/services/chapter_parser.dart';

void main() {
  group('ChapterParser extended heading recognition', () {
    test('splits Chinese headings with optional spaces between 第, numeral, and unit', () {
      const sample = '''
第 12 章 风起青萍
山雨欲来风满楼。

第 三 回 剑影孤舟
江面雾色渐浓。

第100 节 秘境初开
石门轰然洞开。

第 2卷 尘世篇
岁月如流，一晃三年。
''';
      final chapters = ChapterParser.parse(sample);
      expect(chapters.length, 4);
      expect(chapters[0].title, '第 12 章 风起青萍');
      expect(chapters[0].content, '山雨欲来风满楼。');
      expect(chapters[1].title, '第 三 回 剑影孤舟');
      expect(chapters[1].content, '江面雾色渐浓。');
      expect(chapters[2].title, '第100 节 秘境初开');
      expect(chapters[3].title, '第 2卷 尘世篇');
    });

    test('splits 引子, 番外, 终章, and 后记 sections accurately', () {
      const sample = '''
引子 旧梦初醒
长夜将尽，孤灯未熄。

第一章 启程
少年背起行囊离开山村。

终章 万川归海
风云散尽，天地重明。

番外一 十年之后
故人重逢于长安城外。

后记 致读者
感谢一路相伴。
''';
      final chapters = ChapterParser.parse(sample);
      expect(chapters.length, 5);
      expect(chapters.map((c) => c.title).toList(), [
        '引子 旧梦初醒',
        '第一章 启程',
        '终章 万川归海',
        '番外一 十年之后',
        '后记 致读者',
      ]);
      expect(chapters[0].content, contains('孤灯未熄'));
      expect(chapters[2].content, contains('风云散尽'));
      expect(chapters[3].content, contains('故人重逢'));
      expect(chapters[4].content, contains('感谢一路相伴'));
    });

    test('recognizes optional Markdown # heading prefixes', () {
      const sample = '''
# 引子
雾霭笼罩着整座古城。

# 第一章 起点
一切从那个雨夜开始。

## 第 2 章 迷雾重重
街角传来低沉的脚步声。

### 番外：少年游
那年春风得意。

#### 终章 归途
夕阳落在城墙之上。

##### 后记
全书完。

## Chapter 3 Epilogue
The journey continues.
''';
      final chapters = ChapterParser.parse(sample);
      expect(chapters.length, 7);
      expect(chapters[0].title, '# 引子');
      expect(chapters[1].title, '# 第一章 起点');
      expect(chapters[2].title, '## 第 2 章 迷雾重重');
      expect(chapters[3].title, '### 番外：少年游');
      expect(chapters[4].title, '#### 终章 归途');
      expect(chapters[5].title, '##### 后记');
      expect(chapters[6].title, '## Chapter 3 Epilogue');
    });

    test('does not misclassify non-chapter Markdown headings or overlong lines', () {
      const sample = '''
# 第一章 起点
# 普通小标题不会被误判为新章节
第一段正常正文内容。
番外这段话超过四十五个字符因此绝不应该被错误识别成章节标题而是应当继续留在当前章节的正文段落里保持完整。
第二段正常正文内容。

# 终章 落幕
收束全篇。
''';
      final chapters = ChapterParser.parse(sample);
      expect(chapters.length, 2);
      expect(chapters[0].title, '# 第一章 起点');
      expect(chapters[0].content, contains('# 普通小标题不会被误判为新章节'));
      expect(chapters[0].content, contains('番外这段话超过四十五个字符'));
      expect(chapters[1].title, '# 终章 落幕');
      expect(chapters[1].content, '收束全篇。');
    });

    test('preserves compatibility with full-width spaces and legacy empty fallback', () {
      const fullWidthHeading = '''
第　5　章 孤山夜雨
雨滴敲打着竹林。

番外 听风
竹林深处有人家。
''';
      final chapters = ChapterParser.parse(fullWidthHeading);
      expect(chapters.length, 2);
      expect(chapters[0].title, '第　5　章 孤山夜雨');
      expect(chapters[1].title, '番外 听风');

      final empty = ChapterParser.parse('   \n\t  ');
      expect(empty.length, 1);
      expect(empty.first.title, '正文');
    });
  });

  group('ChapterParser.estimateReadingMinutes', () {
    test('returns 0 for empty or whitespace-only text', () {
      expect(ChapterParser.estimateReadingMinutes(''), 0);
      expect(ChapterParser.estimateReadingMinutes('   \n\t\r  '), 0);
      expect(ChapterParser.estimateReadingMinutes('\u3000\u3000 \n'), 0);
    });

    test('returns 1 for short non-empty text and exact boundary length', () {
      expect(ChapterParser.estimateReadingMinutes('一'), 1);
      expect(ChapterParser.estimateReadingMinutes('少年推开了木门。'), 1);
      expect(ChapterParser.estimateReadingMinutes('字' * 450), 1);
    });

    test('rounds up long text according to default and custom charsPerMinute', () {
      expect(ChapterParser.estimateReadingMinutes('字' * 451), 2);
      expect(ChapterParser.estimateReadingMinutes('字' * 900), 2);
      expect(ChapterParser.estimateReadingMinutes('字' * 901), 3);

      expect(
        ChapterParser.estimateReadingMinutes('字' * 600, charsPerMinute: 300),
        2,
      );
      expect(
        ChapterParser.estimateReadingMinutes('字' * 601, charsPerMinute: 300),
        3,
      );
      expect(
        ChapterParser.estimateReadingMinutes('abcde', charsPerMinute: 2),
        3,
      );
    });

    test('excludes ASCII and full-width whitespace from character count', () {
      final padded = '${'字' * 450}   \n\n\t\r\u3000\u3000   ';
      expect(ChapterParser.estimateReadingMinutes(padded), 1);

      final spacedChars = List.filled(451, '字').join(' \n\u3000');
      expect(ChapterParser.estimateReadingMinutes(spacedChars), 2);
    });

    test('safely falls back to default rate when charsPerMinute is non-positive', () {
      expect(
        ChapterParser.estimateReadingMinutes('字' * 451, charsPerMinute: 0),
        2,
      );
      expect(
        ChapterParser.estimateReadingMinutes('字' * 450, charsPerMinute: -100),
        1,
      );
    });
  });
}
