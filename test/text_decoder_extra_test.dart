import 'dart:convert';

import 'package:charset/charset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storyfork/services/text_decoder.dart';

void main() {
  group('TextDecoder.decode extra coverage', () {
    test('returns empty UTF-8 DecodedText for empty byte list', () {
      final decoded = TextDecoder.decode(const []);
      expect(decoded.encodingName, 'UTF-8');
      expect(decoded.text, '');
    });

    test('decodes plain UTF-8 Chinese and ASCII text accurately', () {
      const sample = '第一章 青云初起\n　　林尘推开了木门。';
      final decoded = TextDecoder.decode(utf8.encode(sample));
      expect(decoded.encodingName, 'UTF-8');
      expect(decoded.text, sample);
    });

    test('strips UTF-8 BOM and handles BOM-only input cleanly', () {
      const sample = '序章 剑气长存\n山雨欲来风满楼。';
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(sample)];
      final decoded = TextDecoder.decode(bytes);
      expect(decoded.encodingName, 'UTF-8 BOM');
      expect(decoded.text, sample);
      expect(decoded.text.startsWith('\uFEFF'), isFalse);

      final bomOnly = TextDecoder.decode(const [0xEF, 0xBB, 0xBF]);
      expect(bomOnly.encodingName, 'UTF-8 BOM');
      expect(bomOnly.text, '');
    });

    test('decodes UTF-16 LE with BOM without leading \\uFEFF', () {
      const sample = '第一回 孤舟蓑笠翁\n　　寒江独钓雪。';
      final bytes = const Utf16Encoder().encodeUtf16Le(sample, true);
      final decoded = TextDecoder.decode(bytes);
      expect(decoded.encodingName, 'UTF-16');
      expect(decoded.text, sample);
      expect(decoded.text.startsWith('\uFEFF'), isFalse);
    });

    test('decodes UTF-16 BE with BOM without leading \\uFEFF', () {
      const sample = '第二回 秘境初启\n　　阵纹缓缓亮起。';
      final bytes = const Utf16Encoder().encodeUtf16Be(sample, true);
      final decoded = TextDecoder.decode(bytes);
      expect(decoded.encodingName, 'UTF-16');
      expect(decoded.text, sample);
      expect(decoded.text.startsWith('\uFEFF'), isFalse);
    });

    test('strips residual leading \\uFEFF from double-BOM UTF-16 BE and LE', () {
      const sample = '第三章 残碑秘录';

      // utf16.encode already prepends BE BOM, so prepending FE FF creates a double BOM.
      final doubleBeBytes = [0xFE, 0xFF, ...utf16.encode(sample)];
      final decodedBe = TextDecoder.decode(doubleBeBytes);
      expect(decodedBe.encodingName, 'UTF-16');
      expect(decodedBe.text, sample);
      expect(decodedBe.text.startsWith('\uFEFF'), isFalse);

      // Double LE BOM: FF FE followed by another LE-encoded BOM FF FE.
      final leBody = const Utf16Encoder().encodeUtf16Le(sample, false);
      final doubleLeBytes = [0xFF, 0xFE, 0xFF, 0xFE, ...leBody];
      final decodedLe = TextDecoder.decode(doubleLeBytes);
      expect(decodedLe.encodingName, 'UTF-16');
      expect(decodedLe.text, sample);
      expect(decodedLe.text.startsWith('\uFEFF'), isFalse);
    });

    test('handles BOM-only UTF-16 LE and BE inputs cleanly', () {
      final leEmpty = TextDecoder.decode(const [0xFF, 0xFE]);
      expect(leEmpty.encodingName, 'UTF-16');
      expect(leEmpty.text, '');

      final beEmpty = TextDecoder.decode(const [0xFE, 0xFF]);
      expect(beEmpty.encodingName, 'UTF-16');
      expect(beEmpty.text, '');
    });

    test('falls back to GBK cleanly for legacy Chinese TXT bytes', () {
      const sample = '第四章 坊市奇遇\r\n　　“道友留步！”摊主压低了声音。';
      final gbkBytes = gbk.encode(sample);
      final decoded = TextDecoder.decode(gbkBytes);
      expect(decoded.encodingName, 'GBK');
      expect(decoded.text, sample);
    });
  });

  group('TextDecoder.sanitizeNovelText', () {
    test('returns empty string for empty or control-only input', () {
      expect(TextDecoder.sanitizeNovelText(''), '');
      expect(TextDecoder.sanitizeNovelText('\uFEFF'), '');
      expect(TextDecoder.sanitizeNovelText('\u0000\u0000'), '');
      expect(TextDecoder.sanitizeNovelText('\u0000\uFEFF\u0000'), '');
    });

    test('normalizes CRLF and legacy CR line endings to LF', () {
      const raw = '第一行\r\n第二行\r第三行\n第四行\r\n\r第五行';
      expect(
        TextDecoder.sanitizeNovelText(raw),
        '第一行\n第二行\n第三行\n第四行\n\n第五行',
      );
    });

    test('strips leading and stray \\uFEFF and \\u0000 control characters', () {
      const raw = '\uFEFF\uFEFF第一章\u0000 拂晓\r\u0000\n\uFEFF正文\u0000内容\u0000';
      expect(
        TextDecoder.sanitizeNovelText(raw),
        '第一章 拂晓\n正文内容',
      );
    });

    test('collapses 4 or more consecutive newlines to at most 3 while keeping up to 3', () {
      expect(
        TextDecoder.sanitizeNovelText('段落一\n段落二'),
        '段落一\n段落二',
      );
      expect(
        TextDecoder.sanitizeNovelText('段落一\n\n段落二'),
        '段落一\n\n段落二',
      );
      expect(
        TextDecoder.sanitizeNovelText('段落一\n\n\n段落二'),
        '段落一\n\n\n段落二',
      );
      expect(
        TextDecoder.sanitizeNovelText('段落一\n\n\n\n段落二'),
        '段落一\n\n\n段落二',
      );
      expect(
        TextDecoder.sanitizeNovelText('段落一\n\n\n\n\n\n\n段落二\r\n\r\n\r\n\r\n\r\n段落三'),
        '段落一\n\n\n段落二\n\n\n段落三',
      );
    });

    test('preserves full-width spaces, ASCII spaces, and tab paragraph indentation', () {
      const raw =
          '\uFEFF　　夜色如墨，青云宗外门一片寂静。\r\n\r\n\r\n\r\n'
          '  英文或半角缩进段落。\r'
          '\t制表符缩进段落。\u0000';
      expect(
        TextDecoder.sanitizeNovelText(raw),
        '　　夜色如墨，青云宗外门一片寂静。\n\n\n'
        '  英文或半角缩进段落。\n'
        '\t制表符缩进段落。',
      );
    });
  });
}
