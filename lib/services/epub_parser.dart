import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../models/story_models.dart';
import 'text_decoder.dart';

class ParsedEpub {
  final String title;
  final String author;
  final List<Chapter> chapters;

  const ParsedEpub({
    required this.title,
    required this.author,
    required this.chapters,
  });
}

/// Pure-Dart EPUB 2 & EPUB 3 parser built on `archive` + `xml`.
///
/// Extracts book metadata (title/author), TOC titles (NCX & EPUB3 nav),
/// spine reading order, and clean paragraph-formatted chapter text.
class EpubParser {
  static final RegExp _htmlTagPattern = RegExp(r'<[^>]+>', multiLine: true);
  static final RegExp _scriptStylePattern = RegExp(
    r'<(script|style|head|rt|rp)\b[^>]*>[\s\S]*?</\1>',
    caseSensitive: false,
  );
  static final RegExp _blockBreakPattern = RegExp(
    r'</?(?:p|div|h[1-6]|li|blockquote|tr|section|article|br\s*/?)\b[^>]*>',
    caseSensitive: false,
  );
  static final RegExp _entityPattern = RegExp(
    r'&(?:#[xX]([0-9a-fA-F]+)|#([0-9]+)|([a-zA-Z]+));',
  );

  static const Map<String, String> _namedEntities = {
    'nbsp': ' ',
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'mdash': '—',
    'ndash': '–',
    'hellip': '…',
    'ldquo': '“',
    'rdquo': '”',
    'lsquo': '‘',
    'rsquo': '’',
    'middot': '·',
    'copy': '©',
  };

  static const Set<String> _blockTags = {
    'p',
    'div',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'li',
    'blockquote',
    'section',
    'article',
    'tr',
    'pre',
  };

  static const Set<String> _ignoredTags = {
    'script',
    'style',
    'head',
    'noscript',
    'rt',
    'rp',
  };

  static ParsedEpub parse(List<int> bytes, {String fallbackTitle = '未命名 EPUB'}) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (e) {
      throw FormatException('无法解压 EPUB 文件，请确认文件未损坏且无 DRM 加密：$e');
    }

    final fileMap = <String, ArchiveFile>{};
    final lowerMap = <String, ArchiveFile>{};
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final norm = _normalizePath(file.name);
      fileMap[norm] = file;
      lowerMap[norm.toLowerCase()] = file;
    }

    ArchiveFile? lookup(String path) {
      final norm = _normalizePath(path);
      return fileMap[norm] ?? lowerMap[norm.toLowerCase()];
    }

    // 1. Locate OPF package file via META-INF/container.xml (or fallback scan)
    final opfPath = _findOpfPath(fileMap, lookup);
    if (opfPath == null) {
      throw const FormatException('EPUB 结构缺少 OPF 目录清单，无法解析章节。');
    }

    final opfFile = lookup(opfPath);
    if (opfFile == null) {
      throw FormatException('EPUB 缺少包文件：$opfPath');
    }
    final opfDir = _dirname(opfPath);
    final XmlDocument opfXml;
    try {
      opfXml = XmlDocument.parse(_sanitizeHtmlEntities(_readFileText(opfFile)));
    } catch (e) {
      throw FormatException('EPUB 包清单（OPF）格式损坏，无法解析：$e');
    }

    // 2. Metadata (dc:title, dc:creator)
    final metaTitle = _firstTextByLocalName(opfXml, 'title');
    final metaAuthor = _firstTextByLocalName(opfXml, 'creator');
    final title = (metaTitle != null && metaTitle.trim().isNotEmpty)
        ? metaTitle.trim()
        : fallbackTitle;
    final author = (metaAuthor != null && metaAuthor.trim().isNotEmpty)
        ? metaAuthor.trim()
        : 'EPUB 典藏';

    // 3. Manifest (id -> resolved path) & TOC sources (EPUB3 nav / EPUB2 ncx)
    final manifest = <String, _ManifestItem>{};
    String? navPath;
    String? ncxPath;

    for (final item in _findElementsByLocalName(opfXml, 'item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id == null || href == null || href.isEmpty) continue;

      final mediaType = (item.getAttribute('media-type') ?? '').toLowerCase();
      final props = (item.getAttribute('properties') ?? '').toLowerCase();
      final resolved = _resolveRelative(opfDir, href);
      manifest[id] = _ManifestItem(id: id, path: resolved, mediaType: mediaType);

      if (props.split(RegExp(r'\s+')).contains('nav')) {
        navPath = resolved;
      }
      if (mediaType.contains('dtbncx') || resolved.toLowerCase().endsWith('.ncx')) {
        ncxPath ??= resolved;
      }
    }

    final spineEl = _findElementsByLocalName(opfXml, 'spine').firstOrNull;
    final spineTocId = spineEl?.getAttribute('toc');
    if (spineTocId != null && manifest.containsKey(spineTocId)) {
      ncxPath = manifest[spineTocId]!.path;
    }

    // 4. TOC title map (path -> display chapter title)
    final tocTitles = <String, String>{};
    if (ncxPath != null) {
      final ncxFile = lookup(ncxPath);
      if (ncxFile != null) {
        _parseNcxToc(_readFileText(ncxFile), _dirname(ncxPath), tocTitles);
      }
    }
    if (navPath != null) {
      final navFile = lookup(navPath);
      if (navFile != null) {
        _parseNavToc(_readFileText(navFile), _dirname(navPath), tocTitles);
      }
    }

    // 5. Spine reading order
    final contentPaths = <String>[];
    if (spineEl != null) {
      for (final ref in _findElementsByLocalName(spineEl, 'itemref')) {
        final idref = ref.getAttribute('idref');
        if (idref == null) continue;
        final item = manifest[idref];
        if (item == null) continue;
        if (navPath != null &&
            item.path.toLowerCase() == navPath.toLowerCase()) {
          continue;
        }
        contentPaths.add(item.path);
      }
    }

    if (contentPaths.isEmpty) {
      final fallbackHtml = fileMap.keys
          .where((k) =>
              k.toLowerCase().endsWith('.xhtml') ||
              k.toLowerCase().endsWith('.html') ||
              k.toLowerCase().endsWith('.htm'))
          .toList()
        ..sort();
      contentPaths.addAll(fallbackHtml);
    }

    // 6. Extract chapters in spine order
    final chapters = <Chapter>[];
    for (final path in contentPaths) {
      final file = lookup(path);
      if (file == null) continue;
      final rawHtml = _readFileText(file);
      final extracted = _extractHtmlChapter(rawHtml);
      if (extracted.body.isEmpty) continue;

      final tocTitle = tocTitles[path] ?? tocTitles[path.toLowerCase()];
      final chapterTitle = _pickChapterTitle(
        tocTitle: tocTitle,
        headingTitle: extracted.heading,
        index: chapters.length + 1,
      );
      chapters.add(Chapter(title: chapterTitle, content: extracted.body));
    }

    if (chapters.isEmpty) {
      throw const FormatException('未能从该 EPUB 中提取到可读正文（可能为纯图片扫描版或已加密）。');
    }

    return ParsedEpub(title: title, author: author, chapters: chapters);
  }

  static String? _findOpfPath(
    Map<String, ArchiveFile> fileMap,
    ArchiveFile? Function(String) lookup,
  ) {
    final container = lookup('META-INF/container.xml');
    if (container != null) {
      try {
        final doc = XmlDocument.parse(_readFileText(container));
        for (final rootfile in _findElementsByLocalName(doc, 'rootfile')) {
          final fullPath = rootfile.getAttribute('full-path');
          if (fullPath != null && fullPath.trim().isNotEmpty) {
            return _normalizePath(fullPath);
          }
        }
      } catch (_) {
        // Fallback to scanning .opf below.
      }
    }

    for (final key in fileMap.keys) {
      if (key.toLowerCase().endsWith('.opf')) return key;
    }
    return null;
  }

  static void _parseNcxToc(
    String ncxText,
    String ncxDir,
    Map<String, String> out,
  ) {
    try {
      final doc = XmlDocument.parse(ncxText);
      for (final point in _findElementsByLocalName(doc, 'navPoint')) {
        final labelEl = _findElementsByLocalName(point, 'text').firstOrNull;
        final contentEl = _findElementsByLocalName(point, 'content').firstOrNull;
        final label = labelEl?.innerText.trim() ?? '';
        final src = contentEl?.getAttribute('src') ?? '';
        if (label.isEmpty || src.isEmpty) continue;

        final cleanSrc = src.split('#').first;
        if (cleanSrc.isEmpty) continue;
        final resolved = _resolveRelative(ncxDir, cleanSrc);
        out.putIfAbsent(resolved, () => label);
        out.putIfAbsent(resolved.toLowerCase(), () => label);
      }
    } catch (_) {
      // Ignore malformed NCX gracefully.
    }
  }

  static void _parseNavToc(
    String navText,
    String navDir,
    Map<String, String> out,
  ) {
    try {
      final doc = XmlDocument.parse(_sanitizeHtmlEntities(navText));
      final navs = _findElementsByLocalName(doc, 'nav');
      final tocNav = navs.where((n) {
        final epubType = n.attributes
            .where((a) => a.name.local == 'type')
            .map((a) => a.value.toLowerCase())
            .join(' ');
        return epubType.contains('toc');
      }).firstOrNull;
      final scope = tocNav ?? navs.firstOrNull;
      if (scope == null) return;

      for (final anchor in _findElementsByLocalName(scope, 'a')) {
        final href = anchor.getAttribute('href') ?? '';
        final label = _collapseInlineSpaces(anchor.innerText);
        if (href.isEmpty || label.isEmpty) continue;

        final cleanHref = href.split('#').first;
        if (cleanHref.isEmpty) continue;
        final resolved = _resolveRelative(navDir, cleanHref);
        out.putIfAbsent(resolved, () => label);
        out.putIfAbsent(resolved.toLowerCase(), () => label);
      }
    } catch (_) {
      // Ignore malformed EPUB3 nav gracefully.
    }
  }

  static ({String? heading, String body}) _extractHtmlChapter(String rawHtml) {
    final sanitized = _sanitizeHtmlEntities(rawHtml);
    try {
      final doc = XmlDocument.parse(sanitized);
      final bodyEl = _findElementsByLocalName(doc, 'body').firstOrNull ?? doc.rootElement;

      String? heading;
      for (final tag in const ['h1', 'h2', 'h3']) {
        final h = _findElementsByLocalName(bodyEl, tag).firstOrNull;
        final text = h == null ? '' : _collapseInlineSpaces(h.innerText);
        if (text.isNotEmpty) {
          heading = text;
          break;
        }
      }
      heading ??= _firstTextByLocalName(doc, 'title');

      final buffer = StringBuffer();
      _collectTextFromNode(bodyEl, buffer);
      final paragraphs = _cleanParagraphs(buffer.toString());

      // Avoid repeating the exact heading as the first paragraph of body text.
      if (heading != null &&
          paragraphs.length > 1 &&
          paragraphs.first == heading) {
        paragraphs.removeAt(0);
      }
      return (heading: heading, body: paragraphs.join('\n\n'));
    } catch (_) {
      // Fallback for non-strict HTML4 / malformed XHTML files.
      final withoutScripts = rawHtml.replaceAll(_scriptStylePattern, '');
      final heading =
          _extractFallbackHeading(withoutScripts) ??
          _extractFallbackTagText(rawHtml, 'title');
      final withBreaks = withoutScripts.replaceAll(_blockBreakPattern, '\n');
      final stripped = _decodeCommonEntities(withBreaks.replaceAll(_htmlTagPattern, ''));
      final paragraphs = _cleanParagraphs(stripped);
      if (heading != null &&
          paragraphs.length > 1 &&
          paragraphs.first == heading) {
        paragraphs.removeAt(0);
      }
      return (heading: heading, body: paragraphs.join('\n\n'));
    }
  }

  static String? _extractFallbackHeading(String htmlWithoutScripts) {
    for (final tag in const ['h1', 'h2', 'h3']) {
      final text = _extractFallbackTagText(htmlWithoutScripts, tag);
      if (text != null) return text;
    }
    return null;
  }

  static String? _extractFallbackTagText(String html, String tag) {
    final pattern = RegExp(
      '<$tag\\b[^>]*>([\\s\\S]*?)</$tag>',
      caseSensitive: false,
    );
    for (final match in pattern.allMatches(html)) {
      final rawInner = match.group(1) ?? '';
      final withoutIgnored = rawInner.replaceAll(_scriptStylePattern, '');
      final decoded = _decodeCommonEntities(
        withoutIgnored.replaceAll(_htmlTagPattern, ''),
      );
      final cleaned = _collapseInlineSpaces(decoded);
      if (cleaned.isNotEmpty) return cleaned;
    }
    return null;
  }

  static void _collectTextFromNode(XmlNode node, StringBuffer out) {
    if (node is XmlText || node is XmlCDATA) {
      out.write(node.value);
      return;
    }
    if (node is! XmlElement) {
      for (final child in node.children) {
        _collectTextFromNode(child, out);
      }
      return;
    }

    final tag = node.name.local.toLowerCase();
    if (_ignoredTags.contains(tag)) return;
    if (tag == 'br') {
      out.write('\n');
      return;
    }

    final isBlock = _blockTags.contains(tag);
    if (isBlock) out.write('\n');
    for (final child in node.children) {
      _collectTextFromNode(child, out);
    }
    if (isBlock) out.write('\n');
  }

  static List<String> _cleanParagraphs(String text) {
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final result = <String>[];
    for (final rawLine in normalized.split('\n')) {
      final line = _collapseInlineSpaces(rawLine);
      if (line.isNotEmpty) {
        result.add(line);
      }
    }
    return result;
  }

  static String _collapseInlineSpaces(String input) =>
      input.replaceAll(RegExp(r'[\t\u00A0\u3000 ]+'), ' ').trim();

  static String _pickChapterTitle({
    required String? tocTitle,
    required String? headingTitle,
    required int index,
  }) {
    final candidate = (tocTitle != null && tocTitle.trim().isNotEmpty)
        ? tocTitle.trim()
        : (headingTitle != null && headingTitle.trim().isNotEmpty)
            ? headingTitle.trim()
            : '';
    if (candidate.isEmpty ||
        candidate.toLowerCase() == 'unknown' ||
        candidate.toLowerCase() == 'untitled') {
      return '第 $index 章';
    }
    return candidate;
  }

  static String _readFileText(ArchiveFile file) {
    final bytes = file.readBytes();
    if (bytes == null || bytes.isEmpty) return '';
    return TextDecoder.decode(bytes).text;
  }

  static Iterable<XmlElement> _findElementsByLocalName(
    XmlNode root,
    String localName,
  ) {
    final target = localName.toLowerCase();
    return root.descendants.whereType<XmlElement>().where(
          (el) => el.name.local.toLowerCase() == target,
        );
  }

  static String? _firstTextByLocalName(XmlNode root, String localName) {
    for (final el in _findElementsByLocalName(root, localName)) {
      final text = _collapseInlineSpaces(el.innerText);
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  static String _sanitizeHtmlEntities(String input) {
    return input
        .replaceAll('&nbsp;', '&#160;')
        .replaceAll('&mdash;', '&#8212;')
        .replaceAll('&ndash;', '&#8211;')
        .replaceAll('&hellip;', '&#8230;')
        .replaceAll('&ldquo;', '&#8220;')
        .replaceAll('&rdquo;', '&#8221;')
        .replaceAll('&lsquo;', '&#8216;')
        .replaceAll('&rsquo;', '&#8217;')
        .replaceAll('&middot;', '&#183;')
        .replaceAll('&copy;', '&#169;');
  }

  static String _decodeCommonEntities(String input) {
    return input.replaceAllMapped(_entityPattern, (match) {
      final hex = match.group(1);
      if (hex != null) {
        final codePoint = int.tryParse(hex, radix: 16);
        if (_isValidUnicodeScalar(codePoint)) {
          return String.fromCharCode(codePoint!);
        }
        return match.group(0)!;
      }

      final dec = match.group(2);
      if (dec != null) {
        final codePoint = int.tryParse(dec, radix: 10);
        if (_isValidUnicodeScalar(codePoint)) {
          return String.fromCharCode(codePoint!);
        }
        return match.group(0)!;
      }

      final named = match.group(3);
      if (named != null) {
        return _namedEntities[named.toLowerCase()] ?? match.group(0)!;
      }

      return match.group(0)!;
    });
  }

  static bool _isValidUnicodeScalar(int? codePoint) {
    if (codePoint == null) return false;
    return codePoint >= 0 &&
        codePoint <= 0x10FFFF &&
        (codePoint < 0xD800 || codePoint > 0xDFFF);
  }

  static String _dirname(String path) {
    final idx = path.lastIndexOf('/');
    return idx <= 0 ? '' : path.substring(0, idx);
  }

  static String _resolveRelative(String baseDir, String href) {
    String decodedHref = href;
    try {
      decodedHref = Uri.decodeFull(href);
    } catch (_) {
      // Keep original href if percent encoding is malformed.
    }
    final combined = baseDir.isEmpty ? decodedHref : '$baseDir/$decodedHref';
    return _normalizePath(combined);
  }

  static String _normalizePath(String rawPath) {
    final parts = <String>[];
    for (final segment in rawPath.replaceAll('\\', '/').split('/')) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else {
        parts.add(segment);
      }
    }
    return parts.join('/');
  }
}

class _ManifestItem {
  final String id;
  final String path;
  final String mediaType;

  const _ManifestItem({
    required this.id,
    required this.path,
    required this.mediaType,
  });
}
