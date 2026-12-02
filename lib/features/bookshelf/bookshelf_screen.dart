import 'dart:ui';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_haptics.dart';
import '../../core/theme/storyfork_theme.dart';
import '../../models/story_models.dart';
import '../../services/chapter_parser.dart';
import '../../services/epub_parser.dart';
import '../../services/text_decoder.dart';
import '../reader/reader_screen.dart';
import '../settings/api_settings_sheet.dart';
import '../story_fork/story_fork_screen.dart';

class BookshelfScreen extends StatefulWidget {
  final AppController controller;
  const BookshelfScreen({super.key, required this.controller});

  @override
  State<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends State<BookshelfScreen> {
  bool _importing = false;

  Future<void> _importLocalNovel() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: '导入本地 TXT / EPUB / Markdown 小说',
        type: FileType.custom,
        allowedExtensions: const ['txt', 'epub', 'md'],
      );
      if (files.isEmpty) return;

      final picked = files.first;
      final bytes = await picked.xFile.readAsBytes();
      final isEpub = picked.name.toLowerCase().endsWith('.epub');
      final fallbackTitle = picked.name.replaceAll(
        RegExp(r'\.(txt|epub|md)$', caseSensitive: false),
        '',
      );

      late final Novel novel;
      late final String formatLabel;

      if (isEpub) {
        final parsed = EpubParser.parse(
          bytes,
          fallbackTitle: fallbackTitle.isEmpty ? '本地 EPUB 小说' : fallbackTitle,
        );
        novel = Novel(
          id: 'novel_${DateTime.now().millisecondsSinceEpoch}',
          title: parsed.title,
          author: parsed.author,
          chapters: parsed.chapters,
          addedAt: DateTime.now(),
        );
        formatLabel = 'EPUB';
      } else {
        final decoded = TextDecoder.decode(bytes);
        final sanitized = TextDecoder.sanitizeNovelText(decoded.text);
        final chapters = ChapterParser.parse(sanitized);
        novel = Novel(
          id: 'novel_${DateTime.now().millisecondsSinceEpoch}',
          title: fallbackTitle.isEmpty ? '本地导入小说' : fallbackTitle,
          author: '本地 TXT 典藏',
          chapters: chapters,
          addedAt: DateTime.now(),
        );
        formatLabel = decoded.encodingName;
      }

      await widget.controller.addNovel(novel);
      AppHaptics.milestone();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已上架《${novel.title}》（$formatLabel），共 ${novel.chapters.length} 章',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导入失败：${e.toString().replaceFirst('FormatException: ', '')}')),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _openNovel(Novel novel, {String heroPrefix = 'grid'}) {
    Navigator.of(context).push(
      buildEditorialRoute<void>(
        ReaderScreen(
          controller: widget.controller,
          novelId: novel.id,
          heroTag: '${heroPrefix}_cover_${novel.id}',
        ),
      ),
    );
  }

  void _openBranch(ForkBranch branch) {
    Navigator.of(context).push(
      buildEditorialRoute<void>(
        StoryForkScreen(
          controller: widget.controller,
          initialBranch: branch,
        ),
      ),
    );
  }

  Future<void> _confirmDeleteNovel(Novel novel) async {
    final theme = widget.controller.paperTheme;
    final branchCount = widget.controller.branchesForNovel(novel.id).length;
    final dangerColor = theme.isDark ? const Color(0xFFFF6B6B) : const Color(0xFFC62828);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: theme.cardBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: theme.hairline),
          ),
          title: Text(
            '移除书籍？',
            style: StoryTypography.serifTitle(
              size: 18,
              weight: FontWeight.w800,
              color: theme.inkPrimary,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '确定要将《${novel.title}》从私人藏书阁移除吗？',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: theme.inkSecondary,
                ),
              ),
              if (branchCount > 0) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(
                    color: dangerColor.withValues(alpha: theme.isDark ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: dangerColor.withValues(alpha: theme.isDark ? 0.40 : 0.28),
                    ),
                  ),
                  child: Text(
                    '同时将永久删除关联的 $branchCount 条平行世界存档，此操作无法撤销',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      fontWeight: FontWeight.w700,
                      color: dangerColor,
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                '取消',
                style: TextStyle(
                  color: theme.inkSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: dangerColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(
                '确认移除',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    await widget.controller.deleteNovel(novel.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已移除《${novel.title}》')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final theme = widget.controller.paperTheme;
        final novels = widget.controller.novels;
        final totalBranches = widget.controller.branches.length;
        final configured = widget.controller.apiConfig.isConfigured;

        // Pick featured desk novel: prioritize the most recently updated branch
        // whose novel still exists in the library, else fall back to novels.first.
        Novel? spotlightNovel;
        ForkBranch? latestBranch;
        if (novels.isNotEmpty) {
          final novelById = {for (final novel in novels) novel.id: novel};
          final validBranches = widget.controller.branches
              .where((b) => novelById.containsKey(b.novelId))
              .toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          if (validBranches.isNotEmpty) {
            latestBranch = validBranches.first;
            spotlightNovel = novelById[latestBranch.novelId];
          } else {
            spotlightNovel = novels.first;
          }
        }

        return Scaffold(
          backgroundColor: theme.paperBg,
          body: Stack(
            children: [
              // Subtle warm editorial top wash
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 260,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.6, -0.85),
                        radius: 1.35,
                        colors: [
                          theme.accent.withValues(alpha: theme.isDark ? 0.14 : 0.08),
                          theme.paperBg.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              SafeArea(
                bottom: false,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isCompact = constraints.maxWidth < 430;
                    final crossAxisCount = constraints.maxWidth >= 820
                        ? 4
                        : constraints.maxWidth >= 520
                            ? 3
                            : 2;

                    return CustomScrollView(
                      slivers: [
                        // 1. Editorial Header + 3-State Tactile Paper Switcher
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 14, 18, 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            theme.accent,
                                            Color.lerp(theme.accent, Colors.black, 0.28)!,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(9),
                                        boxShadow: [
                                          BoxShadow(
                                            color: theme.accent.withValues(alpha: 0.28),
                                            blurRadius: 10,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.auto_stories_rounded,
                                        color: Colors.white,
                                        size: 17,
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  'StoryFork',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: StoryTypography.serifTitle(
                                                    size: isCompact ? 23 : 26,
                                                    weight: FontWeight.w800,
                                                    letterSpacing: -0.5,
                                                    color: theme.inkPrimary,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: theme.accent.withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  '典藏版',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.6,
                                                    color: theme.accent,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Tactile 3-state paper pill switcher
                                    _PaperSegmentedControl(
                                      current: theme,
                                      onSelect: (m) {
                                        AppHaptics.selection();
                                        widget.controller.setPaperTheme(m);
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '读到意难平，推门改写结局',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: theme.inkSecondary,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    PressableScale(
                                      onTap: () => showApiSettingsSheet(context, widget.controller),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme.cardBg,
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(color: theme.hairline),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 6.5,
                                              height: 6.5,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: configured
                                                    ? const Color(0xFF2E8B57)
                                                    : const Color(0xFFD9822B),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            ConstrainedBox(
                                              constraints: BoxConstraints(
                                                maxWidth: isCompact ? 105 : 170,
                                              ),
                                              child: Text(
                                                configured
                                                    ? widget.controller.apiConfig.model
                                                    : '免 Key 演示',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: theme.inkPrimary,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 3),
                                            Icon(
                                              Icons.tune_rounded,
                                              size: 12,
                                              color: theme.inkSecondary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        // 2. Hero Visual Set-Piece #1: Active Fate Desk Spotlight Card
                        if (spotlightNovel != null)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                              child: _FateDeskHeroCard(
                                novel: spotlightNovel,
                                theme: theme,
                                branchCount: widget.controller
                                    .branchesForNovel(spotlightNovel.id)
                                    .length,
                                latestBranch: latestBranch,
                                onContinue: () => _openNovel(
                                  spotlightNovel!,
                                  heroPrefix: 'desk',
                                ),
                                onContinueBranch: latestBranch == null
                                    ? null
                                    : () => _openBranch(latestBranch!),
                              ),
                            ),
                          ),

                        // 3. Shelf Section Header
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
                            child: Row(
                              children: [
                                Text(
                                  '私人藏书阁',
                                  style: StoryTypography.serifTitle(
                                    size: 17,
                                    weight: FontWeight.w800,
                                    color: theme.inkPrimary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: theme.elevatedSurface,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${novels.length} 册',
                                    style: StoryTypography.numericLabel(
                                      size: 11.5,
                                      weight: FontWeight.w700,
                                      color: theme.inkSecondary,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '轻触书封沉浸展卷',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: theme.inkSecondary.withValues(alpha: 0.85),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // 4. Hero Visual Set-Piece #2: Physical Illustrated Hardcover Grid
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 2, 20, 126),
                          sliver: SliverGrid(
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: crossAxisCount,
                              mainAxisSpacing: 22,
                              crossAxisSpacing: 18,
                              childAspectRatio: 0.58,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final novel = novels[index];
                                return _HardcoverBookCard(
                                  novel: novel,
                                  theme: theme,
                                  heroTag: 'grid_cover_${novel.id}',
                                  branchCount:
                                      widget.controller.branchesForNovel(novel.id).length,
                                  onTap: () => _openNovel(novel, heroPrefix: 'grid'),
                                  onDelete: novel.isSample
                                      ? null
                                      : () => _confirmDeleteNovel(novel),
                                );
                              },
                              childCount: novels.length,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              // 5. Hero Visual Set-Piece #3: Frosted Glass Thumb-Zone Bottom Dock
              Positioned(
                left: 18,
                right: 18,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(26),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(16, 9, 10, 9),
                              decoration: BoxDecoration(
                                color: theme.cardBg.withValues(alpha: theme.isDark ? 0.86 : 0.90),
                                borderRadius: BorderRadius.circular(26),
                                border: Border.all(color: theme.hairline),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: theme.isDark ? 0.42 : 0.10,
                                    ),
                                    blurRadius: 24,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: theme.accent.withValues(alpha: 0.12),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.alt_route_rounded,
                                      size: 17,
                                      color: theme.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '本地零氪书库',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: theme.inkPrimary,
                                          ),
                                        ),
                                        Text(
                                          totalBranches > 0
                                              ? '已开辟 $totalBranches 条平行时间线'
                                              : '支持 UTF-8 / GBK / EPUB 直导',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: StoryTypography.numericLabel(
                                            size: 11,
                                            weight: FontWeight.w500,
                                            color: theme.inkSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  PressableScale(
                                    onTap: _importing ? null : _importLocalNovel,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 15,
                                        vertical: 11,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            theme.accent,
                                            Color.lerp(theme.accent, Colors.black, 0.18)!,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                        boxShadow: [
                                          BoxShadow(
                                            color: theme.accent.withValues(alpha: 0.30),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (_importing)
                                            const SizedBox(
                                              width: 15,
                                              height: 15,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          else
                                            const Icon(
                                              Icons.add_rounded,
                                              size: 17,
                                              color: Colors.white,
                                            ),
                                          const SizedBox(width: 4),
                                          const Text(
                                            '导入 TXT / EPUB',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.3,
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

class _PaperSegmentedControl extends StatelessWidget {
  final PaperThemeMode current;
  final ValueChanged<PaperThemeMode> onSelect;

  const _PaperSegmentedControl({
    required this.current,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: current.elevatedSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: current.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final mode in PaperThemeMode.values)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(mode),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                decoration: BoxDecoration(
                  color: current == mode ? current.cardBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: current == mode
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: current.isDark ? 0.28 : 0.07,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  mode.shortLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: current == mode ? FontWeight.w800 : FontWeight.w600,
                    color: current == mode ? current.inkPrimary : current.inkSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FateDeskHeroCard extends StatelessWidget {
  final Novel novel;
  final PaperThemeMode theme;
  final int branchCount;
  final ForkBranch? latestBranch;
  final VoidCallback onContinue;
  final VoidCallback? onContinueBranch;

  const _FateDeskHeroCard({
    required this.novel,
    required this.theme,
    required this.branchCount,
    required this.onContinue,
    this.latestBranch,
    this.onContinueBranch,
  });

  @override
  Widget build(BuildContext context) {
    final palette = BookCoverPalette.forId(novel.id);
    final chapterIdx = novel.chapters.isEmpty
        ? 0
        : novel.currentChapterIndex.clamp(0, novel.chapters.length - 1);
    final currentChapterTitle =
        novel.chapters.isEmpty ? '序章' : novel.chapters[chapterIdx].title;
    final activeBranch = latestBranch;
    final branchTitle = activeBranch == null
        ? null
        : (activeBranch.title.trim().isNotEmpty
            ? activeBranch.title.trim()
            : (activeBranch.chapterTitle.trim().isNotEmpty
                ? activeBranch.chapterTitle.trim()
                : currentChapterTitle));

    return PressableScale(
      onTap: onContinue,
      pressedScale: 0.98,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: theme.isDark
                ? [const Color(0xFF21242C), const Color(0xFF17191F)]
                : [
                    Color.lerp(theme.cardBg, const Color(0xFFFBEAD6), 0.42)!,
                    theme.cardBg,
                  ],
          ),
          border: Border.all(
            color: theme.accent.withValues(alpha: theme.isDark ? 0.28 : 0.18),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: theme.isDark ? 0.35 : 0.06),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Miniature Physical Hardcover Sleeve
            SizedBox(
              width: 82,
              height: 114,
              child: Hero(
                tag: 'desk_cover_${novel.id}',
                child: _PhysicalBookCoverArtwork(
                  novel: novel,
                  palette: palette,
                  compact: true,
                ),
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: theme.accent.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            branchCount > 0 ? '⚡ 案头推演中 · $branchCount 世界' : '📖 案头展卷 · ${palette.genreTag}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: StoryTypography.numericLabel(
                              size: 10.5,
                              weight: FontWeight.w800,
                              color: theme.accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    novel.title.replaceAll('（试读）', ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: StoryTypography.serifTitle(
                      size: 16.5,
                      weight: FontWeight.w800,
                      color: theme.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (activeBranch != null && branchTitle != null) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.alt_route_rounded,
                          size: 13,
                          color: theme.accent,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            branchTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: theme.inkPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '已推演 ${activeBranch.turns.length} 幕 · $currentChapterTitle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: StoryTypography.numericLabel(
                        size: 11.5,
                        weight: FontWeight.w600,
                        color: theme.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        PressableScale(
                          onTap: onContinue,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                            decoration: BoxDecoration(
                              color: theme.elevatedSurface,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: theme.hairline),
                            ),
                            child: Text(
                              '读原著',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: theme.inkPrimary,
                              ),
                            ),
                          ),
                        ),
                        PressableScale(
                          onTap: onContinueBranch,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
                            decoration: BoxDecoration(
                              color: theme.accent,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: [
                                BoxShadow(
                                  color: theme.accent.withValues(alpha: 0.26),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '续推世界',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 3),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Text(
                      BookCoverArt.pitchForNovel(novel),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.42,
                        color: theme.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            currentChapterTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: theme.inkSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
                          decoration: BoxDecoration(
                            color: theme.inkPrimary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '继续展卷',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.paperBg,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 13,
                                color: theme.paperBg,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HardcoverBookCard extends StatelessWidget {
  final Novel novel;
  final PaperThemeMode theme;
  final String heroTag;
  final int branchCount;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _HardcoverBookCard({
    required this.novel,
    required this.theme,
    required this.heroTag,
    required this.branchCount,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final palette = BookCoverPalette.forId(novel.id);
    final hasChapters = novel.chapters.isNotEmpty;
    final safeChapterIndex = hasChapters
        ? novel.currentChapterIndex.clamp(0, novel.chapters.length - 1)
        : 0;
    final progress = hasChapters
        ? (safeChapterIndex + 1) / novel.chapters.length
        : 0.0;
    final progressLabel = hasChapters
        ? '${safeChapterIndex + 1}/${novel.chapters.length}章'
        : '0/0章';
    final cleanTitle = novel.title.replaceAll('（试读）', '');

    return PressableScale(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Hero(
                    tag: heroTag,
                    child: _PhysicalBookCoverArtwork(
                      novel: novel,
                      palette: palette,
                      branchCount: branchCount,
                    ),
                  ),
                ),
                if (onDelete != null)
                  Positioned(
                    top: 8,
                    right: 11,
                    child: Tooltip(
                      message: '移除书籍',
                      child: GestureDetector(
                        onTap: onDelete,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.48),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            cleanTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: StoryTypography.serifTitle(
              size: 14,
              weight: FontWeight.w800,
              color: theme.inkPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            novel.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: theme.inkSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 3.5,
                    backgroundColor: theme.inkSecondary.withValues(alpha: 0.15),
                    valueColor: AlwaysStoppedAnimation<Color>(theme.accent),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                progressLabel,
                style: StoryTypography.numericLabel(
                  size: 10.5,
                  color: theme.inkSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Realistic physical hardcover book object:
/// 1) Stacked cream paper page-block on the right edge
/// 2) Full-bleed bespoke editorial illustration
/// 3) Embossed left bookbinding spine crease + gilded genre ribbon
class _PhysicalBookCoverArtwork extends StatelessWidget {
  final Novel novel;
  final BookCoverPalette palette;
  final int branchCount;
  final bool compact;

  const _PhysicalBookCoverArtwork({
    required this.novel,
    required this.palette,
    this.branchCount = 0,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final assetPath = BookCoverArt.assetForNovel(novel);
    final cleanTitle = novel.title.replaceAll('（试读）', '');

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          // 1. Cream physical paper block edge protruding 4px on the right
          Positioned(
            top: 3,
            bottom: 3,
            right: 0,
            left: 6,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF2EAD9),
                borderRadius: BorderRadius.only(
                  topRight: Radius.circular(compact ? 10 : 14),
                  bottomRight: Radius.circular(compact ? 10 : 14),
                ),
                border: Border.all(
                  color: const Color(0xFFD6C8AE),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.24),
                    blurRadius: compact ? 12 : 18,
                    offset: Offset(compact ? 3 : 5, compact ? 6 : 10),
                  ),
                ],
              ),
            ),
          ),

          // 2. Main illustrated hardcover board
          Positioned(
            top: 0,
            bottom: 0,
            left: 0,
            right: 4,
            child: ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(4),
                bottomLeft: const Radius.circular(4),
                topRight: Radius.circular(compact ? 9 : 13),
                bottomRight: Radius.circular(compact ? 9 : 13),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Fallback rich gradient + bespoke cover illustration
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [palette.top, palette.bottom],
                      ),
                    ),
                  ),
                  Image.asset(
                    assetPath,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),

                  // Top & bottom subtle cinematic vignette for crisp foil typography
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.28, 0.56, 1.0],
                        colors: [
                          Colors.black.withValues(alpha: 0.36),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.16),
                          Colors.black.withValues(alpha: 0.84),
                        ],
                      ),
                    ),
                  ),

                  // Physical embossed spine groove along left 11px
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 0,
                    width: compact ? 8 : 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.28),
                            Colors.black.withValues(alpha: 0.42),
                            Colors.white.withValues(alpha: 0.12),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.38, 0.68, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // Subtle inner gilded hairline border
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        compact ? 11 : 15,
                        compact ? 7 : 10,
                        compact ? 7 : 10,
                        compact ? 7 : 10,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(compact ? 5 : 7),
                          border: Border.all(
                            color: palette.gold.withValues(alpha: 0.34),
                            width: 0.75,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Cover badges & foil title on jacket
                  if (!compact)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 13, 13, 13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6.5,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.46),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: palette.gold.withValues(alpha: 0.45),
                                    width: 0.6,
                                  ),
                                ),
                                child: Text(
                                  palette.genreTag,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                    color: palette.gold,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (branchCount > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6.5,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFC25127).withValues(alpha: 0.90),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '⚡ $branchCount',
                                    style: StoryTypography.numericLabel(
                                      size: 9.5,
                                      weight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            cleanTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: StoryTypography.serifTitle(
                              size: 14.5,
                              weight: FontWeight.w800,
                              height: 1.25,
                              color: const Color(0xFFFBF6EC),
                            ).copyWith(
                              shadows: [
                                Shadow(
                                  color: Colors.black.withValues(alpha: 0.75),
                                  offset: const Offset(0, 1.5),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
