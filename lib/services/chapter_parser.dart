import '../models/story_models.dart';

/// Parses raw TXT novel text into clean chapters.
/// Supports Chinese chapters (第X章/回/节/卷/集/部, with optional spaces),
/// special sections (序章/楔子/引子/番外/终章/尾声/后记), optional Markdown `#`
/// prefixes, English chapters (Chapter X), and automatic chunking fallback when
/// no chapter headings exist.
class ChapterParser {
  static final RegExp _headingPattern = RegExp(
    r'^\s*(?:#{1,6}[\s\u3000]*)?(第[\s\u3000]*[零一二三四五六七八九十百千万两0-9]+[\s\u3000]*[章节回卷集部].*|Chapter\s+[0-9]+.*|序章.*|楔子.*|引子.*|番外.*|终章.*|尾声.*|后记.*)$',
    caseSensitive: false,
  );

  static List<Chapter> parse(String rawText, {int fallbackChunkSize = 4000}) {
    final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (normalized.isEmpty) {
      return const [Chapter(title: '正文', content: '（文件内容为空）')];
    }

    final lines = normalized.split('\n');
    final chapters = <Chapter>[];
    String? currentTitle;
    final buffer = StringBuffer();

    void flush() {
      final body = buffer.toString().trim();
      if (currentTitle != null && body.isNotEmpty) {
        chapters.add(Chapter(title: currentTitle, content: body));
      } else if (currentTitle == null && body.isNotEmpty) {
        chapters.add(Chapter(title: '序言', content: body));
      }
      buffer.clear();
    }

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isNotEmpty && trimmed.length <= 45 && _headingPattern.hasMatch(trimmed)) {
        flush();
        currentTitle = trimmed;
      } else {
        buffer.writeln(rawLine);
      }
    }
    flush();

    // If no chapter headings were detected and the text is long, split neatly by paragraph chunks.
    if (chapters.length <= 1 && normalized.length > fallbackChunkSize) {
      return _splitIntoChunks(normalized, fallbackChunkSize);
    }

    return chapters.isEmpty ? [Chapter(title: '正文', content: normalized)] : chapters;
  }

  static List<Chapter> _splitIntoChunks(String text, int chunkSize) {
    final paragraphs = text.split(RegExp(r'\n+'));
    final result = <Chapter>[];
    final current = StringBuffer();
    var index = 1;

    for (final p in paragraphs) {
      if (current.length + p.length > chunkSize && current.isNotEmpty) {
        result.add(Chapter(title: '第 $index 节', content: current.toString().trim()));
        current.clear();
        index++;
      }
      current.writeln(p);
      current.writeln();
    }
    if (current.isNotEmpty) {
      result.add(Chapter(title: '第 $index 节', content: current.toString().trim()));
    }
    return result;
  }

  /// Extracts the trailing context window (default 3000 chars) around the reader's current chapter.
  static String buildContextExcerpt(Novel novel, int chapterIndex, {int maxChars = 3000}) {
    if (novel.chapters.isEmpty) return '';
    final safeIndex = chapterIndex.clamp(0, novel.chapters.length - 1);
    final chapter = novel.chapters[safeIndex];
    final combined = StringBuffer();

    if (safeIndex > 0) {
      final prev = novel.chapters[safeIndex - 1];
      final prevTail = prev.content.length > 600
          ? prev.content.substring(prev.content.length - 600)
          : prev.content;
      combined.writeln('【上一章尾声：${prev.title}】');
      combined.writeln(prevTail);
      combined.writeln();
    }

    combined.writeln('【当前章节：${chapter.title}】');
    combined.writeln(chapter.content);

    final full = combined.toString().trim();
    if (full.length <= maxChars) return full;
    return full.substring(full.length - maxChars);
  }

  /// Estimates reading time in minutes based on non-whitespace character count.
  /// Returns 0 for empty/whitespace-only content, and at least 1 (rounded up)
  /// for any non-empty content.
  static int estimateReadingMinutes(String content, {int charsPerMinute = 450}) {
    final nonWhitespace = content.replaceAll(RegExp(r'[\s\u3000]+'), '');
    if (nonWhitespace.isEmpty) return 0;
    final rate = charsPerMinute <= 0 ? 450 : charsPerMinute;
    return (nonWhitespace.length + rate - 1) ~/ rate;
  }
}
