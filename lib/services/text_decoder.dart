import 'dart:convert';
import 'package:charset/charset.dart';

class DecodedText {
  final String text;
  final String encodingName;

  const DecodedText({required this.text, required this.encodingName});
}

/// Smart novel TXT decoder:
/// 1. Check BOM headers (UTF-8 BOM, UTF-16 LE / BE)
/// 2. Try strict UTF-8 (throws FormatException on legacy GBK bytes)
/// 3. Fallback to GBK/GB2312 (common for legacy Chinese web novels)
/// 4. Final safe fallback to lossy UTF-8 so import never crashes
class TextDecoder {
  static final RegExp _leadingBomPattern = RegExp(r'^\uFEFF+');
  static final RegExp _excessiveNewlinesPattern = RegExp(r'\n{4,}');

  static DecodedText decode(List<int> bytes) {
    if (bytes.isEmpty) {
      return const DecodedText(text: '', encodingName: 'UTF-8');
    }

    // 1. UTF-8 BOM (EF BB BF)
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return DecodedText(
        text: utf8.decode(bytes.sublist(3), allowMalformed: true),
        encodingName: 'UTF-8 BOM',
      );
    }

    // 2. UTF-16 BOM (FF FE = LE, FE FF = BE)
    if (bytes.length >= 2 &&
        ((bytes[0] == 0xFF && bytes[1] == 0xFE) ||
            (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
      final decoded = utf16.decode(bytes);
      return DecodedText(
        text: decoded.replaceFirst(_leadingBomPattern, ''),
        encodingName: 'UTF-16',
      );
    }

    // 3. Strict UTF-8 check
    try {
      return DecodedText(
        text: utf8.decode(bytes, allowMalformed: false),
        encodingName: 'UTF-8',
      );
    } on FormatException {
      // Not valid UTF-8 -> likely legacy Chinese GBK/GB18030
    }

    // 4. Legacy Chinese GBK / GB2312 fallback
    try {
      return DecodedText(
        text: gbk.decode(bytes),
        encodingName: 'GBK',
      );
    } catch (_) {
      return DecodedText(
        text: utf8.decode(bytes, allowMalformed: true),
        encodingName: 'UTF-8 (fallback)',
      );
    }
  }

  /// Sanitizes decoded novel text while preserving paragraph indentation:
  /// - Removes NUL (\u0000) control characters and stray BOM (\uFEFF) markers
  /// - Normalizes CRLF (\r\n) and CR (\r) line endings to LF (\n)
  /// - Collapses 4 or more consecutive newlines into at most 3 (max 2 blank lines)
  static String sanitizeNovelText(String input) {
    if (input.isEmpty) {
      return '';
    }

    return input
        .replaceAll('\u0000', '')
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_excessiveNewlinesPattern, '\n\n\n');
  }
}
