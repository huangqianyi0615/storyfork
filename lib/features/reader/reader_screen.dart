import 'dart:math' as math;
import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_haptics.dart';
import '../../core/theme/storyfork_theme.dart';
import '../../models/story_models.dart';
import '../../services/chapter_parser.dart';
import '../story_fork/export_branch_sheet.dart';
import '../story_fork/story_fork_screen.dart';
import 'reader_paginator.dart';

class ReaderScreen extends StatefulWidget {
  final AppController controller;
  final String novelId;
  final String? heroTag;

  const ReaderScreen({
    super.key,
    required this.controller,
    required this.novelId,
    this.heroTag,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  static const String _pagedModePrefKey = 'storyfork_reader_paged_v1';
  static const String _serifPrefKey = 'storyfork_reader_serif_v1';
  static const String _progressPrefPrefix = 'storyfork_reader_progress_v1_';
  static const double _pagedHorizontalPadding = 24.0;
  static const double _pagedTopInset = 60.0;
  static const double _pagedBottomIslandClearance = 68.0;
  static const double _pagedFooterBarHeight = 28.0;
  static const double _lastPageFooterReserveHeight = 152.0;

  final _scrollController = ScrollController();
  PageController _pageController = PageController();

  bool _showChrome = true;
  bool _useSerif = true;
  bool _isPagedMode = true;

  int _activeChapterIdx = -1;
  int _currentPageIndex = 0;
  int _lastPageCount = 0;
  bool _pendingJumpToLastPage = false;
  double? _pendingRestoreRatio;
  int? _pendingRestoreChapterIdx;
  bool _userHasInteractedWithPage = false;

  String get _progressPrefKey => '$_progressPrefPrefix${widget.novelId}';

  @override
  void initState() {
    super.initState();
    final novel = _findNovel();
    if (novel != null && novel.chapters.isNotEmpty) {
      _activeChapterIdx = novel.currentChapterIndex.clamp(0, novel.chapters.length - 1);
    }
    _loadReaderPrefs();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Novel? _findNovel() {
    for (final novel in widget.controller.novels) {
      if (novel.id == widget.novelId) return novel;
    }
    return null;
  }

  ({int chapterIndex, double ratio})? _parseProgress(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split(':');
    if (parts.length != 2) return null;
    final chapterIndex = int.tryParse(parts[0].trim());
    final ratio = double.tryParse(parts[1].trim());
    if (chapterIndex == null || chapterIndex < 0) return null;
    if (ratio == null || !ratio.isFinite) return null;
    return (chapterIndex: chapterIndex, ratio: ratio.clamp(0.0, 1.0));
  }

  double _ratioForPage(int pageIndex, int totalPages) {
    if (totalPages <= 1) return 0.0;
    return (pageIndex / (totalPages - 1)).clamp(0.0, 1.0);
  }

  int _pageForRatio(double ratio, int totalPages) {
    if (totalPages <= 1) return 0;
    final safeRatio = ratio.isFinite ? ratio.clamp(0.0, 1.0) : 0.0;
    return (safeRatio * (totalPages - 1)).round().clamp(0, totalPages - 1);
  }

  Future<void> _saveReadingProgress(int chapterIdx, double ratio) async {
    if (chapterIdx < 0) return;
    final safeRatio = ratio.isFinite ? ratio.clamp(0.0, 1.0) : 0.0;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_progressPrefKey, '$chapterIdx:${safeRatio.toStringAsFixed(6)}');
    } catch (_) {
      // Non-fatal persistence failure.
    }
  }

  void _syncPageControllerToCurrentPage() {
    if (_pageController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients) {
          _pageController.jumpToPage(_currentPageIndex);
        }
      });
    } else {
      _replacePageController(_currentPageIndex);
    }
  }

  Future<void> _loadReaderPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPaged = prefs.getBool(_pagedModePrefKey);
      final savedSerif = prefs.getBool(_serifPrefKey);
      final savedProgress = _parseProgress(prefs.getString(_progressPrefKey));
      if (!mounted) return;
      final nextPaged = savedPaged ?? _isPagedMode;
      final nextSerif = savedSerif ?? _useSerif;
      final novel = _findNovel();
      final currentChapterIdx = (novel != null && novel.chapters.isNotEmpty)
          ? novel.currentChapterIndex.clamp(0, novel.chapters.length - 1)
          : -1;
      final shouldRestoreProgress = savedProgress != null &&
          !_userHasInteractedWithPage &&
          savedProgress.chapterIndex == currentChapterIdx;

      if (nextPaged != _isPagedMode || nextSerif != _useSerif || shouldRestoreProgress) {
        setState(() {
          _isPagedMode = nextPaged;
          _useSerif = nextSerif;
          if (shouldRestoreProgress) {
            _pendingRestoreChapterIdx = savedProgress.chapterIndex;
            _pendingRestoreRatio = savedProgress.ratio;
          }
        });
      }
    } catch (_) {
      // Keep defaults if preferences are unavailable.
    }
  }

  Future<void> _toggleTypography() async {
    AppHaptics.selection();
    final nextSerif = !_useSerif;
    setState(() {
      _useSerif = nextSerif;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_serifPrefKey, nextSerif);
    } catch (_) {
      // Non-fatal persistence failure.
    }
  }

  Future<void> _toggleReadingMode() async {
    final novel = _findNovel();
    if (novel == null || novel.chapters.isEmpty) return;
    AppHaptics.selection();
    final nextMode = !_isPagedMode;
    if (nextMode) {
      final chapterIdx = novel.currentChapterIndex.clamp(0, novel.chapters.length - 1);
      if (_activeChapterIdx == chapterIdx) {
        _replacePageController(_currentPageIndex);
      } else {
        // Chapter changed while in scroll mode; let _buildPagedReadingSurface
        // synchronize _activeChapterIdx and replace PageController once.
        _pendingJumpToLastPage = false;
      }
    }
    setState(() {
      _isPagedMode = nextMode;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_pagedModePrefKey, nextMode);
    } catch (_) {
      // Non-fatal persistence failure.
    }
  }

  void _replacePageController(int initialPage) {
    final oldController = _pageController;
    _pageController = PageController(initialPage: initialPage);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldController.dispose();
    });
  }

  void _goToChapter(int index, {bool jumpToLastPage = false}) {
    final novel = _findNovel();
    if (novel == null || index < 0 || index >= novel.chapters.length) return;
    AppHaptics.selection();
    _userHasInteractedWithPage = true;
    _pendingRestoreRatio = null;
    _pendingRestoreChapterIdx = null;

    final isSameChapter = index == _activeChapterIdx;
    if (isSameChapter) {
      final targetPage = jumpToLastPage && _lastPageCount > 0 ? _lastPageCount - 1 : 0;
      final targetRatio = _lastPageCount > 0
          ? _ratioForPage(targetPage, _lastPageCount)
          : (jumpToLastPage ? 1.0 : 0.0);
      _pendingJumpToLastPage = !_isPagedMode && jumpToLastPage;
      _saveReadingProgress(index, targetRatio);
      if (_isPagedMode) {
        if (_currentPageIndex != targetPage) {
          setState(() {
            _currentPageIndex = targetPage;
          });
        }
        if (_pageController.hasClients) {
          _pageController.jumpToPage(targetPage);
        } else {
          _replacePageController(targetPage);
        }
      } else {
        _currentPageIndex = targetPage;
      }
    } else {
      _pendingJumpToLastPage = jumpToLastPage;
      _saveReadingProgress(index, jumpToLastPage ? 1.0 : 0.0);
    }

    widget.controller.updateReadingProgress(novel.id, index);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _animateToPage(int targetPage) {
    _userHasInteractedWithPage = true;
    _pendingRestoreRatio = null;
    _pendingRestoreChapterIdx = null;
    if (!_pageController.hasClients) {
      setState(() => _currentPageIndex = targetPage);
      if (_activeChapterIdx >= 0 && _lastPageCount > 0) {
        _saveReadingProgress(_activeChapterIdx, _ratioForPage(targetPage, _lastPageCount));
      }
      return;
    }
    _pageController.animateToPage(
      targetPage,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _goToPreviousPage(int chapterIdx) {
    if (_currentPageIndex > 0) {
      AppHaptics.selection();
      _animateToPage(_currentPageIndex - 1);
    } else if (chapterIdx > 0) {
      _goToChapter(chapterIdx - 1, jumpToLastPage: true);
    }
  }

  void _goToNextPage(List<ReaderPage> pages, int chapterIdx, int totalChapters) {
    if (_currentPageIndex < pages.length - 1) {
      AppHaptics.selection();
      _animateToPage(_currentPageIndex + 1);
    } else if (chapterIdx < totalChapters - 1) {
      _goToChapter(chapterIdx + 1, jumpToLastPage: false);
    }
  }

  void _handlePagedTapUp(
    TapUpDetails details,
    double viewportWidth,
    List<ReaderPage> pages,
    int chapterIdx,
    int totalChapters,
  ) {
    if (viewportWidth <= 0) return;
    final ratio = details.localPosition.dx / viewportWidth;
    if (ratio <= 0.26) {
      _goToPreviousPage(chapterIdx);
    } else if (ratio >= 0.74) {
      _goToNextPage(pages, chapterIdx, totalChapters);
    } else {
      setState(() => _showChrome = !_showChrome);
    }
  }

  void _openFork({ForkBranch? existing}) {
    final novel = _findNovel();
    if (novel == null || novel.chapters.isEmpty) return;
    AppHaptics.milestone();
    final chapterIdx = novel.currentChapterIndex.clamp(0, novel.chapters.length - 1);
    final chapter = novel.chapters[chapterIdx];

    final branch = existing ??
        ForkBranch(
          id: 'branch_${DateTime.now().millisecondsSinceEpoch}',
          novelId: novel.id,
          chapterIndex: chapterIdx,
          chapterTitle: chapter.title,
          title: '${chapter.title} · 平行世界',
          originalExcerpt: ChapterParser.buildContextExcerpt(novel, chapterIdx),
          turns: const [],
          updatedAt: DateTime.now(),
        );

    Navigator.of(context).push(
      buildEditorialRoute<void>(
        StoryForkScreen(
          controller: widget.controller,
          initialBranch: branch,
        ),
      ),
    );
  }

  void _showChaptersSheet() {
    final novel = _findNovel();
    if (novel == null) return;
    AppHaptics.selection();
    final theme = widget.controller.paperTheme;
    final branches = widget.controller.branchesForNovel(novel.id);
    final branchCountsByChapter = <int, int>{};
    for (final branch in branches) {
      branchCountsByChapter[branch.chapterIndex] =
          (branchCountsByChapter[branch.chapterIndex] ?? 0) + 1;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.cardBg,
      showDragHandle: true,
      builder: (ctx) {
        if (novel.chapters.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              '本书暂无可读章节',
              style: TextStyle(fontSize: 14, height: 1.6, color: theme.inkPrimary),
            ),
          );
        }
        return _ChaptersSheet(
          novel: novel,
          theme: theme,
          branchCountsByChapter: branchCountsByChapter,
          onSelectChapter: (originalIndex) {
            Navigator.pop(ctx);
            _goToChapter(originalIndex);
          },
        );
      },
    );
  }

  void _showBranchesSheet() {
    final novel = _findNovel();
    if (novel == null) return;
    AppHaptics.selection();
    final branches = widget.controller.branchesForNovel(widget.novelId);
    final theme = widget.controller.paperTheme;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: theme.cardBg,
      showDragHandle: true,
      builder: (ctx) {
        if (branches.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              '本书还没有平行世界分支。点击下方「穿书介入」即可在不破坏原著的前提下亲手改写剧情！',
              style: TextStyle(fontSize: 14, height: 1.6, color: theme.inkPrimary),
            ),
          );
        }
        return ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: branches.length,
          separatorBuilder: (_, _) => Divider(height: 1, color: theme.hairline),
          itemBuilder: (_, i) {
            final b = branches[i];
            final displayTitle = b.title.trim().isNotEmpty ? b.title.trim() : b.chapterTitle;
            final chapterLabel = b.chapterTitle.trim();
            final subtitleText = chapterLabel.isNotEmpty && chapterLabel != displayTitle
                ? '$chapterLabel · 已推演 ${b.turns.length} 幕平行剧情'
                : '已推演 ${b.turns.length} 幕平行剧情';
            return ListTile(
              leading: Icon(Icons.alt_route_rounded, color: theme.accent),
              title: Text(
                displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700, color: theme.inkPrimary),
              ),
              subtitle: Text(
                subtitleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: StoryTypography.numericLabel(size: 12, color: theme.inkSecondary),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (b.turns.isNotEmpty)
                    IconButton(
                      tooltip: '导出 (MD/TXT)',
                      onPressed: () {
                        final originalChapter =
                            (b.chapterIndex >= 0 && b.chapterIndex < novel.chapters.length)
                                ? novel.chapters[b.chapterIndex]
                                : null;
                        Navigator.pop(ctx);
                        showExportBranchSheet(
                          context: context,
                          branch: b,
                          theme: theme,
                          novelTitle: novel.title,
                          novelAuthor: novel.author,
                          originalChapter: originalChapter,
                        );
                      },
                      icon: Icon(Icons.ios_share_rounded, size: 19, color: theme.inkPrimary),
                    ),
                  Icon(Icons.chevron_right, color: theme.inkSecondary),
                ],
              ),
              onTap: () {
                Navigator.pop(ctx);
                _openFork(existing: b);
              },
            );
          },
        );
      },
    );
  }

  Widget _buildBookplateHeader({
    required Novel novel,
    required Chapter chapter,
    required int chapterIdx,
    required PaperThemeMode theme,
    required double fontSize,
    required String coverAsset,
    bool compactSpacing = false,
  }) {
    final titleStyle = StoryTypography.serifTitle(
      size: fontSize + 3,
      weight: FontWeight.w800,
      color: theme.inkPrimary,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.cardBg.withValues(alpha: theme.isDark ? 0.55 : 0.72),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.hairline),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 42,
                height: 58,
                child: Hero(
                  tag: widget.heroTag ?? 'grid_cover_${novel.id}',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.asset(
                      coverAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => ColoredBox(color: theme.accent),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '第 ${chapterIdx + 1} / ${novel.chapters.length} 章 · 原著卷宗',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: StoryTypography.numericLabel(
                        size: 11,
                        weight: FontWeight.w700,
                        color: theme.accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      chapter.title,
                      style: titleStyle,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: compactSpacing ? 16 : 22),
        Row(
          children: [
            Container(
              width: 28,
              height: 2,
              decoration: BoxDecoration(
                color: theme.accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                novel.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.inkSecondary,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(height: 1, color: theme.hairline),
            ),
          ],
        ),
        SizedBox(height: compactSpacing ? 18 : 24),
      ],
    );
  }

  Widget _buildChapterEndFooter({
    required Novel novel,
    required int chapterIdx,
    required PaperThemeMode theme,
    bool compact = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: compact ? 14 : 20),
        GestureDetector(
          onTap: () => _openFork(),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 14 : 16,
              vertical: compact ? 12 : 16,
            ),
            decoration: BoxDecoration(
              color: theme.accent.withValues(alpha: theme.isDark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: theme.accent.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, color: theme.accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '读到这里觉得憋屈或想试探另一种结局？随时点击下方「穿书介入」开启平行世界。',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: theme.inkPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: compact ? 12 : 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: chapterIdx > 0 ? () => _goToChapter(chapterIdx - 1) : null,
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.symmetric(vertical: compact ? 10 : 12),
                  side: BorderSide(color: theme.hairline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.chevron_left),
                label: const Text('上一章'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: chapterIdx < novel.chapters.length - 1
                    ? () => _goToChapter(chapterIdx + 1)
                    : null,
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.symmetric(vertical: compact ? 10 : 12),
                  side: BorderSide(color: theme.hairline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.chevron_right),
                label: const Text('下一章'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildScrollReadingSurface({
    required Novel novel,
    required Chapter chapter,
    required int chapterIdx,
    required PaperThemeMode theme,
    required double fontSize,
    required String coverAsset,
  }) {
    final paragraphs = chapter.content
        .split(RegExp(r'\r?\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => setState(() => _showChrome = !_showChrome),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(26, 72, 26, 148),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildBookplateHeader(
                    novel: novel,
                    chapter: chapter,
                    chapterIdx: chapterIdx,
                    theme: theme,
                    fontSize: fontSize,
                    coverAsset: coverAsset,
                  ),
                  for (final p in paragraphs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Text(
                        '　　$p',
                        style: StoryTypography.readingBody(
                          size: fontSize,
                          color: theme.inkPrimary,
                          useSerif: _useSerif,
                        ),
                      ),
                    ),
                  _buildChapterEndFooter(
                    novel: novel,
                    chapterIdx: chapterIdx,
                    theme: theme,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPagedReadingSurface({
    required Novel novel,
    required Chapter chapter,
    required int chapterIdx,
    required PaperThemeMode theme,
    required double fontSize,
    required String coverAsset,
  }) {
    final bodyStyle = StoryTypography.readingBody(
      size: fontSize,
      color: theme.inkPrimary,
      useSerif: _useSerif,
    );
    final titleStyle = StoryTypography.serifTitle(
      size: fontSize + 3,
      weight: FontWeight.w800,
      color: theme.inkPrimary,
    );
    final textScaler = MediaQuery.textScalerOf(context);

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewportWidth = constraints.maxWidth;
          final viewportHeight = constraints.maxHeight;
          final contentColumnWidth = math.min(viewportWidth, 680.0);
          final pageContentWidth = math.max(16.0, contentColumnWidth - _pagedHorizontalPadding * 2);
          final pageContentHeight = math.max(
            16.0,
            viewportHeight -
                _pagedTopInset -
                _pagedBottomIslandClearance -
                _pagedFooterBarHeight,
          );

          final pages = ReaderPaginator.paginate(
            chapterTitle: chapter.title,
            content: chapter.content,
            pageSize: Size(pageContentWidth, pageContentHeight),
            bodyStyle: bodyStyle,
            titleStyle: titleStyle,
            chapterIndex: chapterIdx,
            useSerif: _useSerif,
            lastPageFooterHeight: pageContentHeight > 260 ? _lastPageFooterReserveHeight : 0.0,
            textScaler: textScaler,
          );

          // Synchronize page index when switching chapters, restoring persisted progress,
          // or when typography/viewport reflows pages.
          if (_activeChapterIdx != chapterIdx) {
            final initialPage = _pendingJumpToLastPage
                ? pages.length - 1
                : (_pendingRestoreRatio != null &&
                        _pendingRestoreChapterIdx == chapterIdx &&
                        !_userHasInteractedWithPage)
                    ? _pageForRatio(_pendingRestoreRatio!, pages.length)
                    : 0;
            _activeChapterIdx = chapterIdx;
            _pendingJumpToLastPage = false;
            _pendingRestoreRatio = null;
            _pendingRestoreChapterIdx = null;
            _currentPageIndex = initialPage;
            _lastPageCount = pages.length;
            _replacePageController(initialPage);
          } else if (_pendingRestoreRatio != null &&
              _pendingRestoreChapterIdx == chapterIdx &&
              !_userHasInteractedWithPage) {
            final restoredPage = _pageForRatio(_pendingRestoreRatio!, pages.length);
            _pendingRestoreRatio = null;
            _pendingRestoreChapterIdx = null;
            _lastPageCount = pages.length;
            if (restoredPage != _currentPageIndex) {
              _currentPageIndex = restoredPage;
              _syncPageControllerToCurrentPage();
            }
          } else if (_lastPageCount == 0) {
            // Initial layout for the active chapter before any reflow occurs.
            _lastPageCount = pages.length;
            if (_currentPageIndex >= pages.length) {
              _currentPageIndex = pages.length - 1;
              _syncPageControllerToCurrentPage();
            }
          } else if (_lastPageCount != pages.length) {
            final ratio = _ratioForPage(_currentPageIndex, _lastPageCount);
            final remapped = _pageForRatio(ratio, pages.length);
            _lastPageCount = pages.length;
            if (remapped != _currentPageIndex) {
              _currentPageIndex = remapped;
              _syncPageControllerToCurrentPage();
            }
            _saveReadingProgress(chapterIdx, _ratioForPage(_currentPageIndex, pages.length));
          }

          final safePageIndex = _currentPageIndex.clamp(0, pages.length - 1);
          final currentPage = pages[safePageIndex];

          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: (details) => _handlePagedTapUp(
              details,
              viewportWidth,
              pages,
              chapterIdx,
              novel.chapters.length,
            ),
            child: Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    key: ValueKey('reader_page_view_${novel.id}_$chapterIdx'),
                    controller: _pageController,
                    itemCount: pages.length,
                    onPageChanged: (index) {
                      if (_currentPageIndex != index) {
                        _userHasInteractedWithPage = true;
                        _pendingRestoreRatio = null;
                        _pendingRestoreChapterIdx = null;
                        AppHaptics.selection();
                        setState(() {
                          _currentPageIndex = index;
                        });
                        _saveReadingProgress(chapterIdx, _ratioForPage(index, pages.length));
                      }
                    },
                    itemBuilder: (context, index) {
                      final page = pages[index];
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              _pagedHorizontalPadding,
                              _pagedTopInset,
                              _pagedHorizontalPadding,
                              _pagedBottomIslandClearance,
                            ),
                            child: SingleChildScrollView(
                              physics: const NeverScrollableScrollPhysics(),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (page.isFirstPage)
                                    _buildBookplateHeader(
                                      novel: novel,
                                      chapter: chapter,
                                      chapterIdx: chapterIdx,
                                      theme: theme,
                                      fontSize: fontSize,
                                      coverAsset: coverAsset,
                                      compactSpacing: true,
                                    ),
                                  if (page.text.isNotEmpty)
                                    Text(
                                      page.text,
                                      style: bodyStyle,
                                    ),
                                  if (page.isLastPage)
                                    _buildChapterEndFooter(
                                      novel: novel,
                                      chapterIdx: chapterIdx,
                                      theme: theme,
                                      compact: true,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Quiet editorial tabular progress footer
                SizedBox(
                  height: _pagedFooterBarHeight,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: _pagedHorizontalPadding,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '第 ${currentPage.pageIndex + 1} / ${currentPage.totalPages} 页 · ${chapter.title}',
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: StoryTypography.numericLabel(
                                  size: 11.5,
                                  weight: FontWeight.w500,
                                  color: theme.inkSecondary.withValues(alpha: 0.82),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTopCapsule({
    required String label,
    required PaperThemeMode theme,
    required VoidCallback onTap,
    bool highlighted = false,
    String? tooltip,
  }) {
    final pill = GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: highlighted
              ? theme.accent.withValues(alpha: theme.isDark ? 0.22 : 0.12)
              : theme.elevatedSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: highlighted ? theme.accent.withValues(alpha: 0.38) : theme.hairline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: highlighted ? theme.accent : theme.inkPrimary,
          ),
        ),
      ),
    );

    if (tooltip == null) return pill;
    return Tooltip(message: tooltip, child: pill);
  }

  Widget _buildEmptyStateScaffold({
    required PaperThemeMode theme,
    required String title,
    required String message,
    required IconData icon,
  }) {
    return Scaffold(
      backgroundColor: theme.paperBg,
      appBar: AppBar(
        backgroundColor: theme.paperBg,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.maybePop(context),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: theme.inkPrimary,
          ),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: StoryTypography.serifTitle(
            size: 16,
            weight: FontWeight.w800,
            color: theme.inkPrimary,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 42, color: theme.inkSecondary),
                const SizedBox(height: 14),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: StoryTypography.serifTitle(
                    size: 16,
                    weight: FontWeight.w700,
                    color: theme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () => Navigator.maybePop(context),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: theme.hairline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: Icon(Icons.arrow_back_rounded, size: 18, color: theme.inkPrimary),
                  label: Text(
                    '返回书架',
                    style: TextStyle(color: theme.inkPrimary, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final novel = _findNovel();
        final theme = widget.controller.paperTheme;
        if (novel == null) {
          return _buildEmptyStateScaffold(
            theme: theme,
            title: '阅读器',
            message: '未找到对应书籍，可能已被移除',
            icon: Icons.menu_book_outlined,
          );
        }
        if (novel.chapters.isEmpty) {
          return _buildEmptyStateScaffold(
            theme: theme,
            title: novel.title.replaceAll('（试读）', ''),
            message: '本书暂无可读章节',
            icon: Icons.auto_stories_outlined,
          );
        }
        final fontSize = widget.controller.fontSize;
        final chapterIdx = novel.currentChapterIndex.clamp(0, novel.chapters.length - 1);
        final chapter = novel.chapters[chapterIdx];
        final branches = widget.controller.branchesForNovel(novel.id);
        final coverAsset = BookCoverArt.assetForNovel(novel);

        return Scaffold(
          backgroundColor: theme.paperBg,
          body: Stack(
            children: [
              // 1. Main Editorial Reading Surface (Paged or Vertical Scroll)
              if (_isPagedMode)
                _buildPagedReadingSurface(
                  novel: novel,
                  chapter: chapter,
                  chapterIdx: chapterIdx,
                  theme: theme,
                  fontSize: fontSize,
                  coverAsset: coverAsset,
                )
              else
                _buildScrollReadingSurface(
                  novel: novel,
                  chapter: chapter,
                  chapterIdx: chapterIdx,
                  theme: theme,
                  fontSize: fontSize,
                  coverAsset: coverAsset,
                ),

              // 2. Frosted Top Navigation Chrome
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                top: _showChrome ? 0 : -110,
                left: 0,
                right: 0,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.paperBg.withValues(alpha: 0.86),
                        border: Border(bottom: BorderSide(color: theme.hairline)),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Row(
                            children: [
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                                padding: EdgeInsets.zero,
                                onPressed: () => Navigator.pop(context),
                                icon: Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  size: 18,
                                  color: theme.inkPrimary,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  novel.title.replaceAll('（试读）', ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: StoryTypography.serifTitle(
                                    size: 15.5,
                                    weight: FontWeight.w800,
                                    color: theme.inkPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Serif / Sans reading typography toggle
                              _buildTopCapsule(
                                label: _useSerif ? '宋体' : '黑体',
                                theme: theme,
                                tooltip: '切换宋体/黑体',
                                onTap: _toggleTypography,
                              ),
                              const SizedBox(width: 6),
                              // Paged / Scroll dual reading mode toggle
                              _buildTopCapsule(
                                label: _isPagedMode ? '翻页' : '滚屏',
                                theme: theme,
                                highlighted: _isPagedMode,
                                tooltip: '切换左右翻页/上下滚屏',
                                onTap: _toggleReadingMode,
                              ),
                              IconButton(
                                tooltip: '目录',
                                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                                padding: EdgeInsets.zero,
                                onPressed: _showChaptersSheet,
                                icon: Icon(
                                  Icons.format_list_bulleted_rounded,
                                  color: theme.inkPrimary,
                                ),
                              ),
                              IconButton(
                                tooltip: '平行世界存档',
                                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                                padding: EdgeInsets.zero,
                                onPressed: _showBranchesSheet,
                                icon: Badge(
                                  isLabelVisible: branches.isNotEmpty,
                                  label: Text('${branches.length}'),
                                  child: Icon(Icons.alt_route_rounded, color: theme.inkPrimary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // 3. Floating Frosted Glass Reading Island (Bottom Thumb Zone)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                bottom: _showChrome ? (_isPagedMode ? _pagedFooterBarHeight : 0) : -160,
                left: 14,
                right: 14,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 700),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
                              decoration: BoxDecoration(
                                color: theme.cardBg.withValues(alpha: theme.isDark ? 0.88 : 0.92),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: theme.hairline),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: theme.isDark ? 0.42 : 0.10,
                                    ),
                                    blurRadius: 22,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  for (final m in PaperThemeMode.values)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 7),
                                      child: GestureDetector(
                                        onTap: () {
                                          AppHaptics.selection();
                                          widget.controller.setPaperTheme(m);
                                        },
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 180),
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            color: m.paperBg,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: theme == m
                                                  ? theme.accent
                                                  : theme.inkSecondary.withValues(alpha: 0.35),
                                              width: theme == m ? 2.4 : 1,
                                            ),
                                          ),
                                          child: Center(
                                            child: Text(
                                              m.shortLabel.substring(0, 1),
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: m.inkPrimary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  IconButton(
                                    tooltip: '缩小字号',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      AppHaptics.selection();
                                      widget.controller.setFontSize(fontSize - 1.5);
                                    },
                                    icon: Icon(
                                      Icons.text_decrease_rounded,
                                      size: 19,
                                      color: theme.inkPrimary,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '放大字号',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      AppHaptics.selection();
                                      widget.controller.setFontSize(fontSize + 1.5);
                                    },
                                    icon: Icon(
                                      Icons.text_increase_rounded,
                                      size: 19,
                                      color: theme.inkPrimary,
                                    ),
                                  ),
                                  const Spacer(),
                                  PressableScale(
                                    onTap: () => _openFork(),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 11,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            theme.accent,
                                            Color.lerp(theme.accent, Colors.black, 0.20)!,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                        boxShadow: [
                                          BoxShadow(
                                            color: theme.accent.withValues(alpha: 0.34),
                                            blurRadius: 14,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.bolt_rounded, size: 18, color: Colors.white),
                                          SizedBox(width: 4),
                                          Text(
                                            '穿书介入',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ChaptersSheet extends StatefulWidget {
  final Novel novel;
  final PaperThemeMode theme;
  final Map<int, int> branchCountsByChapter;
  final ValueChanged<int> onSelectChapter;

  const _ChaptersSheet({
    required this.novel,
    required this.theme,
    required this.branchCountsByChapter,
    required this.onSelectChapter,
  });

  @override
  State<_ChaptersSheet> createState() => _ChaptersSheetState();
}

class _ChaptersSheetState extends State<_ChaptersSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _descending = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final mediaQuery = MediaQuery.of(context);
    final availableHeight =
        mediaQuery.size.height - mediaQuery.viewInsets.bottom - mediaQuery.padding.top - 48;
    final sheetHeight = math.max(
      220.0,
      math.min(mediaQuery.size.height * 0.78, availableHeight),
    );

    final chapters = widget.novel.chapters;
    final entries = List.generate(
      chapters.length,
      (index) => (index: index, chapter: chapters[index]),
    );
    final ordered = _descending ? entries.reversed : entries;
    final normalizedQuery = _query.trim().toLowerCase();
    final filtered = normalizedQuery.isEmpty
        ? ordered.toList()
        : ordered
            .where((entry) => entry.chapter.title.toLowerCase().contains(normalizedQuery))
            .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: SizedBox(
        height: sheetHeight,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 2, 14, 10),
                child: Row(
                  children: [
                    Text(
                      '目录',
                      style: StoryTypography.serifTitle(
                        size: 18,
                        weight: FontWeight.w800,
                        color: theme.inkPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: theme.elevatedSurface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: theme.hairline),
                      ),
                      child: Text(
                        '共 ${chapters.length} 章',
                        style: StoryTypography.numericLabel(
                          size: 11.5,
                          weight: FontWeight.w600,
                          color: theme.inkSecondary,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Tooltip(
                      message: '切换正序/倒序',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          AppHaptics.selection();
                          setState(() => _descending = !_descending);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: _descending
                                ? theme.accent.withValues(alpha: theme.isDark ? 0.22 : 0.12)
                                : theme.elevatedSurface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: _descending
                                  ? theme.accent.withValues(alpha: 0.38)
                                  : theme.hairline,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.swap_vert_rounded,
                                size: 15,
                                color: _descending ? theme.accent : theme.inkPrimary,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                _descending ? '倒序' : '正序',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _descending ? theme.accent : theme.inkPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  style: TextStyle(fontSize: 13.5, color: theme.inkPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '搜索章节标题...',
                    hintStyle: TextStyle(fontSize: 13.5, color: theme.inkSecondary),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: theme.inkSecondary,
                    ),
                    prefixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            tooltip: '清除搜索',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: theme.inkSecondary,
                            ),
                          )
                        : null,
                    filled: true,
                    fillColor: theme.elevatedSurface,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: theme.hairline),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: theme.hairline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: theme.accent.withValues(alpha: 0.65)),
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: theme.hairline),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.search_off_rounded,
                                size: 32,
                                color: theme.inkSecondary,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '未找到匹配章节',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: theme.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 20),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: theme.hairline),
                        itemBuilder: (_, idx) {
                          final entry = filtered[idx];
                          final originalIndex = entry.index;
                          final chapter = entry.chapter;
                          final selected = originalIndex == widget.novel.currentChapterIndex;
                          final branchCount =
                              widget.branchCountsByChapter[originalIndex] ?? 0;

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                            title: Text(
                              chapter.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: StoryTypography.serifTitle(
                                size: 15,
                                weight: selected ? FontWeight.w800 : FontWeight.w500,
                                color: selected ? theme.accent : theme.inkPrimary,
                              ),
                            ),
                            trailing: (branchCount > 0 || selected)
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (branchCount > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: theme.accent.withValues(
                                              alpha: theme.isDark ? 0.20 : 0.11,
                                            ),
                                            borderRadius: BorderRadius.circular(999),
                                            border: Border.all(
                                              color: theme.accent.withValues(alpha: 0.32),
                                            ),
                                          ),
                                          child: Text(
                                            '⚡ $branchCount',
                                            style: StoryTypography.numericLabel(
                                              size: 11,
                                              weight: FontWeight.w700,
                                              color: theme.accent,
                                            ),
                                          ),
                                        ),
                                      if (branchCount > 0 && selected)
                                        const SizedBox(width: 8),
                                      if (selected)
                                        Icon(
                                          Icons.check_circle_rounded,
                                          size: 18,
                                          color: theme.accent,
                                        ),
                                    ],
                                  )
                                : null,
                            onTap: () => widget.onSelectChapter(originalIndex),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
