import 'dart:collection';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Immutable model representing a single paginated page within a chapter.
class ReaderPage {
  final int pageIndex;
  final int totalPages;
  final String text;
  final bool isFirstPage;
  final bool isLastPage;

  const ReaderPage({
    required this.pageIndex,
    required this.totalPages,
    required this.text,
    required this.isFirstPage,
    required this.isLastPage,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ReaderPage &&
        other.pageIndex == pageIndex &&
        other.totalPages == totalPages &&
        other.text == text &&
        other.isFirstPage == isFirstPage &&
        other.isLastPage == isLastPage;
  }

  @override
  int get hashCode => Object.hash(pageIndex, totalPages, text, isFirstPage, isLastPage);
}

class _PaginationCacheKey {
  final int chapterIndex;
  final int widthTenths;
  final int heightTenths;
  final int fontSizeTenths;
  final int titleFontSizeTenths;
  final bool useSerif;
  final int footerHeightTenths;
  final int headerHeightTenths;
  final int textScaleTenths;
  final String chapterTitle;
  final String content;

  const _PaginationCacheKey({
    required this.chapterIndex,
    required this.widthTenths,
    required this.heightTenths,
    required this.fontSizeTenths,
    required this.titleFontSizeTenths,
    required this.useSerif,
    required this.footerHeightTenths,
    required this.headerHeightTenths,
    required this.textScaleTenths,
    required this.chapterTitle,
    required this.content,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is _PaginationCacheKey &&
        other.chapterIndex == chapterIndex &&
        other.widthTenths == widthTenths &&
        other.heightTenths == heightTenths &&
        other.fontSizeTenths == fontSizeTenths &&
        other.titleFontSizeTenths == titleFontSizeTenths &&
        other.useSerif == useSerif &&
        other.footerHeightTenths == footerHeightTenths &&
        other.headerHeightTenths == headerHeightTenths &&
        other.textScaleTenths == textScaleTenths &&
        other.chapterTitle == chapterTitle &&
        (identical(other.content, content) || other.content == content);
  }

  @override
  int get hashCode => Object.hash(
        chapterIndex,
        widthTenths,
        heightTenths,
        fontSizeTenths,
        titleFontSizeTenths,
        useSerif,
        footerHeightTenths,
        headerHeightTenths,
        textScaleTenths,
        chapterTitle,
        content.length,
        content.hashCode,
      );
}

/// High-precision, zero-dependency chapter text paginator backed by [TextPainter]
/// with bounded LRU in-memory caching.
class ReaderPaginator {
  static const int _maxCacheEntries = 48;
  static const String paragraphIndent = '　　';

  static final LinkedHashMap<_PaginationCacheKey, List<ReaderPage>> _cache =
      LinkedHashMap<_PaginationCacheKey, List<ReaderPage>>();

  /// Clears all cached pagination results.
  static void clearCache() => _cache.clear();

  /// Number of currently cached pagination results (useful for diagnostics/tests).
  static int get cacheSize => _cache.length;

  /// Normalizes raw chapter content into cleanly indented paragraphs separated by
  /// blank lines (`\n\n`).
  static String normalizeContent(String content) {
    if (content.isEmpty) return '';
    final paragraphs = content
        .split(RegExp(r'\r?\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (paragraphs.isEmpty) return '';
    return paragraphs.map((p) => '$paragraphIndent$p').join('\n\n');
  }

  /// Estimates the vertical height reserved on page 0 for the classical bookplate
  /// header (miniature cover + chapter index badge + wrapped chapter title + author divider).
  static double estimateFirstPageHeaderHeight({
    required String chapterTitle,
    required double pageWidth,
    required TextStyle titleStyle,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    // Bookplate horizontal insets: container padding (14 * 2) + border (2) +
    // miniature cover (42) + gap (12) = 84px.
    final titleMaxWidth = math.max(40.0, pageWidth - 84.0);
    final painter = TextPainter(
      text: TextSpan(
        text: chapterTitle.trim().isEmpty ? ' ' : chapterTitle.trim(),
        style: titleStyle,
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: titleMaxWidth);
    final titleHeight = painter.height;
    painter.dispose();

    // Cover height is 58px; right column has 11px label (~16px) + 4px gap + titleHeight.
    final cardInnerHeight = math.max(58.0, 22.0 + titleHeight);
    // Card vertical padding (28) + border (2) + gap (16) + author row (~20) + gap (18).
    return 30.0 + cardInnerHeight + 16.0 + 20.0 + 18.0;
  }

  /// Paginates [content] into a non-empty list of [ReaderPage] slices fitted to [pageSize].
  ///
  /// Guarantees:
  /// - Always returns at least 1 page (even for empty content or degenerate viewports).
  /// - Never splits UTF-16 surrogate pairs or enters an infinite loop.
  /// - Caches identical `(chapterIndex, pageSize, fontSize, useSerif)` pagination queries.
  static List<ReaderPage> paginate({
    required String chapterTitle,
    required String content,
    required Size pageSize,
    required TextStyle bodyStyle,
    required TextStyle titleStyle,
    int chapterIndex = -1,
    bool? useSerif,
    double lastPageFooterHeight = 0.0,
    double? firstPageHeaderHeight,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final resolvedUseSerif = useSerif ?? (bodyStyle.fontFamilyFallback?.isNotEmpty ?? false);
    final key = _PaginationCacheKey(
      chapterIndex: chapterIndex,
      widthTenths: pageSize.width.isFinite ? (pageSize.width * 10).round() : -1,
      heightTenths: pageSize.height.isFinite ? (pageSize.height * 10).round() : -1,
      fontSizeTenths: ((bodyStyle.fontSize ?? 18.0) * 10).round(),
      titleFontSizeTenths: ((titleStyle.fontSize ?? 21.0) * 10).round(),
      useSerif: resolvedUseSerif,
      footerHeightTenths: (lastPageFooterHeight * 10).round(),
      headerHeightTenths: firstPageHeaderHeight == null ? -1 : (firstPageHeaderHeight * 10).round(),
      textScaleTenths: (textScaler.scale(10.0) * 10).round(),
      chapterTitle: chapterTitle,
      content: content,
    );

    final cached = _cache.remove(key);
    if (cached != null) {
      // Refresh LRU recency.
      _cache[key] = cached;
      return cached;
    }

    final result = _computePages(
      chapterTitle: chapterTitle,
      content: content,
      pageSize: pageSize,
      bodyStyle: bodyStyle,
      titleStyle: titleStyle,
      lastPageFooterHeight: lastPageFooterHeight,
      firstPageHeaderHeight: firstPageHeaderHeight,
      textScaler: textScaler,
    );

    _cache[key] = result;
    if (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    return result;
  }

  static List<ReaderPage> _computePages({
    required String chapterTitle,
    required String content,
    required Size pageSize,
    required TextStyle bodyStyle,
    required TextStyle titleStyle,
    required double lastPageFooterHeight,
    required double? firstPageHeaderHeight,
    required TextScaler textScaler,
  }) {
    final normalized = normalizeContent(content);
    if (normalized.isEmpty) {
      return const [
        ReaderPage(
          pageIndex: 0,
          totalPages: 1,
          text: '',
          isFirstPage: true,
          isLastPage: true,
        ),
      ];
    }

    if (!pageSize.width.isFinite ||
        !pageSize.height.isFinite ||
        pageSize.width <= 0 ||
        pageSize.height <= 0) {
      return [
        ReaderPage(
          pageIndex: 0,
          totalPages: 1,
          text: normalized,
          isFirstPage: true,
          isLastPage: true,
        ),
      ];
    }

    final effectiveWidth = math.max(16.0, pageSize.width);
    final effectiveHeight = math.max(16.0, pageSize.height);

    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    );

    try {
      // Measure single line height for lower-bound guards.
      painter.text = TextSpan(text: '测', style: bodyStyle);
      painter.layout(maxWidth: effectiveWidth);
      final singleLineHeight = math.max(12.0, painter.height);

      final rawHeaderHeight = firstPageHeaderHeight ??
          estimateFirstPageHeaderHeight(
            chapterTitle: chapterTitle,
            pageWidth: effectiveWidth,
            titleStyle: titleStyle,
            textScaler: textScaler,
          );

      // Ensure page 0 always reserves enough room for at least ~1 line on tiny viewports.
      final clampedHeaderHeight = math.min(
        math.max(0.0, rawHeaderHeight),
        math.max(0.0, effectiveHeight - singleLineHeight * 1.15),
      );
      final firstPageBodyHeight = math.max(singleLineHeight, effectiveHeight - clampedHeaderHeight);

      final rawSlices = <String>[];
      var cursor = 0;
      var pageNumber = 0;
      final maxIterations = normalized.length + 2;

      while (cursor < normalized.length && pageNumber < maxIterations) {
        // Trim stray leading newlines at page boundaries so pages start cleanly.
        while (cursor < normalized.length && normalized.codeUnitAt(cursor) == 0x0A) {
          cursor++;
        }
        if (cursor >= normalized.length) break;

        final availableHeight = pageNumber == 0 ? firstPageBodyHeight : effectiveHeight;
        final end = _findFittingEndIndex(
          painter: painter,
          text: normalized,
          start: cursor,
          maxWidth: effectiveWidth,
          maxHeight: availableHeight,
          bodyStyle: bodyStyle,
          singleLineHeight: singleLineHeight,
        );

        final rawChunk = normalized.substring(cursor, end);
        final trimmedChunk = _trimTrailingNewlines(rawChunk);
        if (trimmedChunk.isNotEmpty) {
          rawSlices.add(trimmedChunk);
        }

        // Strict forward progress guarantee.
        cursor = end > cursor ? end : _advanceOneCodePoint(normalized, cursor);
        pageNumber++;
      }

      if (rawSlices.isEmpty) {
        rawSlices.add(normalized);
      }

      // If caller requests reserved space for an end-of-chapter footer card,
      // check whether the final page leaves enough room. If not, peel off the
      // trailing lines into a new final page so there is never vertical overflow
      // and never an empty final page.
      if (lastPageFooterHeight > 0 && rawSlices.isNotEmpty) {
        final lastIsFirst = rawSlices.length == 1;
        final lastAvailHeight = lastIsFirst ? firstPageBodyHeight : effectiveHeight;
        final lastText = rawSlices.last;

        painter.text = TextSpan(text: lastText, style: bodyStyle);
        painter.layout(maxWidth: effectiveWidth);
        if (painter.height + lastPageFooterHeight > lastAvailHeight) {
          final targetSplitHeight = lastAvailHeight - lastPageFooterHeight;
          if (targetSplitHeight >= singleLineHeight * 1.5) {
            final splitIdx = _findFittingEndIndex(
              painter: painter,
              text: lastText,
              start: 0,
              maxWidth: effectiveWidth,
              maxHeight: targetSplitHeight,
              bodyStyle: bodyStyle,
              singleLineHeight: singleLineHeight,
            );
            var secondStart = splitIdx;
            while (secondStart < lastText.length && lastText.codeUnitAt(secondStart) == 0x0A) {
              secondStart++;
            }
            final firstPart = _trimTrailingNewlines(lastText.substring(0, splitIdx));
            final secondPart = secondStart < lastText.length
                ? _trimTrailingNewlines(lastText.substring(secondStart))
                : '';
            if (firstPart.isNotEmpty && secondPart.isNotEmpty) {
              rawSlices[rawSlices.length - 1] = firstPart;
              rawSlices.add(secondPart);
            }
          }
        }
      }

      final total = rawSlices.length;
      return List<ReaderPage>.unmodifiable(
        List<ReaderPage>.generate(
          total,
          (i) => ReaderPage(
            pageIndex: i,
            totalPages: total,
            text: rawSlices[i],
            isFirstPage: i == 0,
            isLastPage: i == total - 1,
          ),
        ),
      );
    } finally {
      painter.dispose();
    }
  }

  /// Uses windowed binary search over [TextPainter] layout height to find the
  /// largest end index in `(start, text.length]` whose rendered height fits
  /// within [maxHeight].
  static int _findFittingEndIndex({
    required TextPainter painter,
    required String text,
    required int start,
    required double maxWidth,
    required double maxHeight,
    required TextStyle bodyStyle,
    required double singleLineHeight,
  }) {
    final fontSize = math.max(8.0, bodyStyle.fontSize ?? 18.0);
    final estLines = math.max(1, (maxHeight / singleLineHeight).ceil() + 3);
    final estCharsPerLine = math.max(4, (maxWidth / (fontSize * 0.42)).ceil() + 6);
    var window = math.max(48, estLines * estCharsPerLine);

    // 1. Expand window until it overflows or reaches end of text.
    var hi = _snapToCodePointBoundary(
      text,
      math.min(text.length, start + window),
      preferForward: true,
    );
    while (true) {
      if (_fits(painter, text, start, hi, maxWidth, maxHeight, bodyStyle)) {
        if (hi >= text.length) {
          return text.length;
        }
        window *= 2;
        hi = _snapToCodePointBoundary(
          text,
          math.min(text.length, start + window),
          preferForward: true,
        );
      } else {
        break;
      }
    }

    // 2. Binary search in [lo, hi) for the largest fitting slice.
    var lo = start;
    var best = start;
    while (lo < hi) {
      final rawMid = (lo + hi + 1) >> 1;
      var mid = _snapToCodePointBoundary(text, rawMid, preferForward: false);
      if (mid <= lo) {
        mid = _snapToCodePointBoundary(text, rawMid, preferForward: true);
      }
      if (mid <= lo || mid > hi) break;

      if (_fits(painter, text, start, mid, maxWidth, maxHeight, bodyStyle)) {
        best = mid;
        lo = mid;
      } else {
        hi = _snapToCodePointBoundary(text, mid - 1, preferForward: false);
      }
    }

    // 3. Always guarantee at least 1 full Unicode code point of progress.
    if (best <= start) {
      return _advanceOneCodePoint(text, start);
    }

    // 4. Gently avoid splitting an ASCII word mid-token when a nearby space exists.
    if (best < text.length && _isAsciiWordChar(text.codeUnitAt(best - 1)) && _isAsciiWordChar(text.codeUnitAt(best))) {
      final minSearch = math.max(start + 1, best - 18);
      for (var i = best - 1; i >= minSearch; i--) {
        final cu = text.codeUnitAt(i);
        if (cu == 0x20 || cu == 0x0A || cu == 0x09) {
          final snapped = i + 1;
          if (snapped > start) {
            return snapped;
          }
          break;
        }
      }
    }

    return best;
  }

  static bool _fits(
    TextPainter painter,
    String text,
    int start,
    int end,
    double maxWidth,
    double maxHeight,
    TextStyle bodyStyle,
  ) {
    final slice = _trimTrailingNewlines(text.substring(start, end));
    if (slice.isEmpty) return true;
    painter.text = TextSpan(text: slice, style: bodyStyle);
    painter.layout(maxWidth: maxWidth);
    return painter.height <= maxHeight + 0.5;
  }

  static String _trimTrailingNewlines(String input) {
    var end = input.length;
    while (end > 0 && input.codeUnitAt(end - 1) == 0x0A) {
      end--;
    }
    return end == input.length ? input : input.substring(0, end);
  }

  static int _snapToCodePointBoundary(
    String text,
    int index, {
    required bool preferForward,
  }) {
    if (index <= 0) return 0;
    if (index >= text.length) return text.length;
    final unit = text.codeUnitAt(index);
    if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return preferForward ? math.min(text.length, index + 1) : index - 1;
    }
    return index;
  }

  static int _advanceOneCodePoint(String text, int start) {
    if (start >= text.length) return text.length;
    final unit = text.codeUnitAt(start);
    if (unit >= 0xD800 && unit <= 0xDBFF && start + 1 < text.length) {
      return start + 2;
    }
    return start + 1;
  }

  static bool _isAsciiWordChar(int codeUnit) {
    return (codeUnit >= 0x30 && codeUnit <= 0x39) ||
        (codeUnit >= 0x41 && codeUnit <= 0x5A) ||
        (codeUnit >= 0x61 && codeUnit <= 0x7A);
  }
}
