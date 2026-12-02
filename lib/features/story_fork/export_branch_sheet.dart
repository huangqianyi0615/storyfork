import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/storyfork_theme.dart';
import '../../models/story_models.dart';
import '../../services/story_exporter.dart';

enum _ExportSheetMode { document, storyCard }

Future<void> showExportBranchSheet({
  required BuildContext context,
  required ForkBranch branch,
  required PaperThemeMode theme,
  String? novelTitle,
  String? novelAuthor,
  Chapter? originalChapter,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: theme.paperBg,
    builder: (_) => _ExportBranchSheet(
      branch: branch,
      theme: theme,
      novelTitle: novelTitle,
      novelAuthor: novelAuthor,
      originalChapter: originalChapter,
    ),
  );
}

class _ExportBranchSheet extends StatefulWidget {
  final ForkBranch branch;
  final PaperThemeMode theme;
  final String? novelTitle;
  final String? novelAuthor;
  final Chapter? originalChapter;

  const _ExportBranchSheet({
    required this.branch,
    required this.theme,
    this.novelTitle,
    this.novelAuthor,
    this.originalChapter,
  });

  @override
  State<_ExportBranchSheet> createState() => _ExportBranchSheetState();
}

class _ExportBranchSheetState extends State<_ExportBranchSheet> {
  final GlobalKey _cardBoundaryKey = GlobalKey(debugLabel: 'story_export_card_boundary');

  _ExportSheetMode _mode = _ExportSheetMode.document;
  ExportFormat _format = ExportFormat.markdown;
  bool _includeExcerpt = true;
  bool _includeOriginalChapter = false;
  bool _includeStoryState = true;
  bool _includeTurnStates = false;
  bool _showCardStoryState = true;
  bool _showCardActionQuote = true;
  bool _saving = false;

  String get _bookName {
    final trimmed = widget.novelTitle?.trim() ?? '';
    return trimmed.isEmpty ? '原著小说' : trimmed;
  }

  String get _chapterAnchor {
    final branchChapter = widget.branch.chapterTitle.trim();
    if (branchChapter.isNotEmpty) return branchChapter;
    final origTitle = widget.originalChapter?.title.trim() ?? '';
    if (origTitle.isNotEmpty) return origTitle;
    return '未命名章节';
  }

  String get _branchDisplayTitle {
    final title = widget.branch.title.trim();
    return title.isEmpty ? '平行世界分支' : title;
  }

  String? get _latestUserAction {
    for (var i = widget.branch.turns.length - 1; i >= 0; i--) {
      final cleaned = widget.branch.turns[i].userAction
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleaned.isNotEmpty) return cleaned;
    }
    return null;
  }

  String get _exportedText => StoryExporter.formatBranch(
        branch: widget.branch,
        format: _format,
        novelTitle: widget.novelTitle,
        novelAuthor: widget.novelAuthor,
        originalChapter: widget.originalChapter,
        includeExcerpt: _includeExcerpt,
        includeOriginalChapter: _includeOriginalChapter,
        includeStoryState: _includeStoryState,
        includeTurnStates: _includeTurnStates,
      );

  String _buildCardShareText() {
    final buf = StringBuffer();
    buf.writeln('《$_bookName》· $_branchDisplayTitle');
    buf.writeln('章节锚点：$_chapterAnchor（共 ${widget.branch.turns.length} 幕）');

    final action = _latestUserAction;
    if (_showCardActionQuote && action != null) {
      buf.writeln();
      buf.writeln('「$action」');
    }

    buf.writeln();
    buf.writeln(StoryExporter.extractCardExcerpt(widget.branch));

    final state = widget.branch.latestState;
    if (_showCardStoryState && state != null) {
      buf.writeln();
      buf.writeln('当前局势：${state.protagonistStatus.trim().isEmpty ? '局势初变' : state.protagonistStatus.trim()}');
      final topChars = state.characters.take(2).toList(growable: false);
      if (topChars.isNotEmpty) {
        final summary = topChars.map((c) {
          final delta = c.delta > 0
              ? ' (+${c.delta})'
              : c.delta < 0
                  ? ' (${c.delta})'
                  : '';
          return '${c.name}·${c.attitude}·好感${c.affinity}$delta';
        }).join(' / ');
        buf.writeln('关键人物：$summary');
      }
    }

    buf.writeln();
    buf.write('—— StoryFork · 平行世界典藏');
    return buf.toString();
  }

  Future<void> _copyToClipboard() async {
    final text = _exportedText;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制 ${_format.label} 全文（共 ${text.length} 字）到剪贴板'),
      ),
    );
  }

  Future<void> _copyCardText() async {
    final text = _buildCardShareText();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已复制故事卡片文案到剪贴板'),
      ),
    );
  }

  Future<void> _saveToFile() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final text = _exportedText;
      final fileName = StoryExporter.suggestedFileName(
        branch: widget.branch,
        format: _format,
        novelTitle: widget.novelTitle,
      );
      final bytes = Uint8List.fromList(utf8.encode(text));
      final savedUri = await FilePicker.saveFile(
        dialogTitle: '导出平行世界故事',
        fileName: fileName,
        bytes: bytes,
        mimeType: _format.mimeType,
      );

      if (!mounted) return;
      if (savedUri == null) return;

      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已导出《$fileName》')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存文件失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveCardPng() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw StateError('故事卡片尚未完成渲染，请稍后重试');
      }
      final image = await boundary.toImage(pixelRatio: 2.5);
      ByteData? byteData;
      try {
        byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (byteData == null) {
        throw StateError('PNG 图像编码失败');
      }

      final pngBytes = byteData.buffer.asUint8List();
      final fileName = StoryExporter.suggestedCardFileName(
        branch: widget.branch,
        novelTitle: widget.novelTitle,
      );
      final savedUri = await FilePicker.saveFile(
        dialogTitle: '保存故事卡片',
        fileName: fileName,
        bytes: pngBytes,
        mimeType: 'image/png',
      );

      if (!mounted) return;
      if (savedUri == null) return;

      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已保存故事卡片《$fileName》')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存故事卡片失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildModeSwitcher(PaperThemeMode theme) {
    Widget buildTab({
      required _ExportSheetMode mode,
      required IconData icon,
      required String label,
    }) {
      final selected = _mode == mode;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => setState(() => _mode = mode),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            decoration: BoxDecoration(
              color: selected ? theme.cardBg : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: selected
                    ? theme.accent.withValues(alpha: 0.45)
                    : Colors.transparent,
                width: 1.1,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: theme.isDark ? 0.2 : 0.05,
                        ),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? theme.accent : theme.inkSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? theme.accent : theme.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.elevatedSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.hairline),
      ),
      child: Row(
        children: [
          buildTab(
            mode: _ExportSheetMode.document,
            icon: Icons.description_outlined,
            label: '文稿导出',
          ),
          const SizedBox(width: 4),
          buildTab(
            mode: _ExportSheetMode.storyCard,
            icon: Icons.style_outlined,
            label: '故事卡片',
          ),
        ],
      ),
    );
  }

  Widget _buildStoryCardSection(PaperThemeMode theme, bool hasState) {
    final latestAction = _latestUserAction;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasState || latestAction != null) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (hasState)
                FilterChip(
                  label: const Text('显示 RPG 局势徽章'),
                  selected: _showCardStoryState,
                  onSelected: (v) => setState(() => _showCardStoryState = v),
                  selectedColor: theme.accent.withValues(alpha: 0.18),
                  checkmarkColor: theme.accent,
                  labelStyle: TextStyle(fontSize: 12, color: theme.inkPrimary),
                ),
              if (latestAction != null)
                FilterChip(
                  label: const Text('显示行动引语'),
                  selected: _showCardActionQuote,
                  onSelected: (v) => setState(() => _showCardActionQuote = v),
                  selectedColor: theme.accent.withValues(alpha: 0.18),
                  checkmarkColor: theme.accent,
                  labelStyle: TextStyle(fontSize: 12, color: theme.inkPrimary),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        KeyedSubtree(
          key: const Key('story_export_card'),
          child: RepaintBoundary(
            key: _cardBoundaryKey,
            child: _buildStoryCardPoster(theme),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _copyCardText,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text(
                  '复制卡片文案',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _saving ? null : _saveCardPng,
                style: FilledButton.styleFrom(
                  backgroundColor: theme.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.image_outlined, size: 17),
                label: const Text(
                  '保存卡片 PNG',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStoryCardPoster(PaperThemeMode theme) {
    final excerpt = StoryExporter.extractCardExcerpt(widget.branch);
    final latestAction = _latestUserAction;
    final latestState = widget.branch.latestState;
    final topCharacters = latestState == null
        ? const <CharacterStatus>[]
        : latestState.characters.take(2).toList(growable: false);
    final updatedAt = widget.branch.updatedAt;
    final dateStamp =
        '${updatedAt.year.toString().padLeft(4, '0')}.${updatedAt.month.toString().padLeft(2, '0')}.${updatedAt.day.toString().padLeft(2, '0')}';

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [theme.cardBg, theme.paperBg],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.accent.withValues(alpha: theme.isDark ? 0.42 : 0.3),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: theme.isDark ? 0.32 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.hairline, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Chapter anchor & turn count row
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.accent.withValues(
                          alpha: theme.isDark ? 0.2 : 0.11,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.bookmark_rounded,
                            size: 12.5,
                            color: theme.accent,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _chapterAnchor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: theme.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '第 ${widget.branch.turns.length} 幕',
                    style: StoryTypography.numericLabel(
                      size: 11.5,
                      color: theme.inkSecondary,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Book title & branch title
              Text(
                '《$_bookName》',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: StoryTypography.serifTitle(
                  size: 19,
                  color: theme.inkPrimary,
                  weight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: theme.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _branchDisplayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: theme.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),

              // Player key action quote
              if (_showCardActionQuote && latestAction != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  decoration: BoxDecoration(
                    color: theme.elevatedSurface.withValues(
                      alpha: theme.isDark ? 0.72 : 0.65,
                    ),
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(10),
                      bottomRight: Radius.circular(10),
                    ),
                    border: Border(
                      left: BorderSide(color: theme.accent, width: 3),
                    ),
                  ),
                  child: Text(
                    '「$latestAction」',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      fontWeight: FontWeight.w700,
                      color: theme.inkPrimary,
                    ),
                  ),
                ),
              ],

              // Highlight narrative excerpt
              const SizedBox(height: 12),
              Text(
                excerpt,
                style: StoryTypography.readingBody(
                  size: 13.5,
                  color: theme.inkPrimary.withValues(alpha: 0.92),
                  useSerif: true,
                  height: 1.72,
                ),
              ),

              // RPG protagonist status & top 2 character affinity badges
              if (_showCardStoryState && latestState != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.elevatedSurface.withValues(
                      alpha: theme.isDark ? 0.68 : 0.58,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: theme.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 13.5,
                            color: theme.accent,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              latestState.protagonistStatus.trim().isEmpty
                                  ? '局势初变'
                                  : latestState.protagonistStatus.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: theme.inkPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (topCharacters.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final c in topCharacters)
                              _buildCharacterAffinityBadge(theme, c),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              // Collector colophon footer
              const SizedBox(height: 14),
              Container(height: 1, color: theme.hairline),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.auto_stories_rounded,
                    size: 14,
                    color: theme.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'StoryFork · 平行世界典藏',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: theme.inkSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    dateStamp,
                    style: StoryTypography.numericLabel(
                      size: 11,
                      color: theme.inkSecondary,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCharacterAffinityBadge(
    PaperThemeMode theme,
    CharacterStatus character,
  ) {
    final name = character.name.trim().isEmpty ? '未知人物' : character.name.trim();
    final attitude =
        character.attitude.trim().isEmpty ? '观望' : character.attitude.trim();
    final deltaText = character.delta > 0
        ? ' +${character.delta}'
        : character.delta < 0
            ? ' ${character.delta}'
            : '';
    final isPositive = character.affinity >= 0;
    final badgeAccent = isPositive
        ? (theme.isDark ? const Color(0xFF7AD39B) : const Color(0xFF2B7A4B))
        : (theme.isDark ? const Color(0xFFF08B7D) : const Color(0xFFB54032));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.cardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: badgeAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        '$name · $attitude · 好感${character.affinity}$deltaText',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: theme.inkPrimary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final preview = _exportedText;
    final hasState = widget.branch.latestState != null;
    final hasAnyTurnState = widget.branch.turns.any((t) => t.storyState != null);
    final hasOriginalChapter = widget.originalChapter != null &&
        widget.originalChapter!.content.trim().isNotEmpty;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.auto_stories_rounded, color: theme.accent, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '导出平行世界',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: theme.inkPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.cardBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _mode == _ExportSheetMode.storyCard
                        ? '${widget.branch.turns.length} 幕 · PNG'
                        : '${widget.branch.turns.length} 幕 · ${preview.length} 字',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: theme.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Mode switcher: Document export vs Story Card
            _buildModeSwitcher(theme),
            const SizedBox(height: 14),

            if (_mode == _ExportSheetMode.storyCard)
              _buildStoryCardSection(theme, hasState)
            else ...[
              // Format selector cards
              Row(
                children: [
                  for (final fmt in ExportFormat.values) ...[
                    if (fmt != ExportFormat.values.first) const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _format = fmt),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _format == fmt
                                ? theme.accent.withValues(alpha: 0.12)
                                : theme.cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _format == fmt
                                  ? theme.accent
                                  : theme.inkSecondary.withValues(alpha: 0.18),
                              width: _format == fmt ? 1.6 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      fmt.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: _format == fmt
                                            ? theme.accent
                                            : theme.inkPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '.${fmt.extension}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: theme.inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                fmt.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.4,
                                  color: theme.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Options chips
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilterChip(
                    label: const Text('附带原著切入锚点'),
                    selected: _includeExcerpt,
                    onSelected: (v) => setState(() => _includeExcerpt = v),
                    selectedColor: theme.accent.withValues(alpha: 0.18),
                    checkmarkColor: theme.accent,
                    labelStyle: TextStyle(fontSize: 12, color: theme.inkPrimary),
                  ),
                  if (hasOriginalChapter)
                    FilterChip(
                      label: const Text('附带原章节全文'),
                      selected: _includeOriginalChapter,
                      onSelected: (v) =>
                          setState(() => _includeOriginalChapter = v),
                      selectedColor: theme.accent.withValues(alpha: 0.18),
                      checkmarkColor: theme.accent,
                      labelStyle:
                          TextStyle(fontSize: 12, color: theme.inkPrimary),
                    ),
                  if (hasState)
                    FilterChip(
                      label: const Text('附带 RPG 局势档案'),
                      selected: _includeStoryState,
                      onSelected: (v) => setState(() => _includeStoryState = v),
                      selectedColor: theme.accent.withValues(alpha: 0.18),
                      checkmarkColor: theme.accent,
                      labelStyle:
                          TextStyle(fontSize: 12, color: theme.inkPrimary),
                    ),
                  if (hasAnyTurnState)
                    FilterChip(
                      label: const Text('附带每幕状态演进'),
                      selected: _includeTurnStates,
                      onSelected: (v) => setState(() => _includeTurnStates = v),
                      selectedColor: theme.accent.withValues(alpha: 0.18),
                      checkmarkColor: theme.accent,
                      labelStyle:
                          TextStyle(fontSize: 12, color: theme.inkPrimary),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Live export preview
              Container(
                height: 168,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.cardBg.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.inkSecondary.withValues(alpha: 0.16),
                  ),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    preview,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.55,
                      color: theme.inkSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _copyToClipboard,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text(
                        '复制全文',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _saveToFile,
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_alt_rounded, size: 18),
                      label: Text(
                        '保存为 .${_format.extension}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
