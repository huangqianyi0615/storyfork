import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/state/app_controller.dart';
import '../../core/theme/app_haptics.dart';
import '../../core/theme/storyfork_theme.dart';
import '../../models/story_models.dart';

/// Opens the interactive Fate Tree Map bottom sheet showing all parallel-world
/// branches for the active novel, with smooth Bezier connections, tactile paper
/// cards, branch switching, forking from any turn, and safe branch deletion.
Future<void> showFateTreeSheet({
  required BuildContext context,
  required AppController controller,
  required ForkBranch activeBranch,
  required ValueChanged<ForkBranch> onSelectBranch,
  required Future<void> Function(ForkBranch source, int turnIndex) onForkNewWorld,
  ValueChanged<ForkBranch>? onBranchUpdated,
}) {
  final theme = controller.paperTheme;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: theme.paperBg,
    builder: (_) => _FateTreeSheet(
      controller: controller,
      initialActiveBranch: activeBranch,
      onSelectBranch: onSelectBranch,
      onForkNewWorld: onForkNewWorld,
      onBranchUpdated: onBranchUpdated,
    ),
  );
}

class _TreeNodeLayout {
  final String id;
  final ForkBranch? branch; // null indicates the virtual original-novel root
  final Rect rect;
  final int depth;

  const _TreeNodeLayout({
    required this.id,
    required this.branch,
    required this.rect,
    required this.depth,
  });

  bool get isOriginRoot => branch == null;
}

class _TreeEdgeLayout {
  final _TreeNodeLayout from;
  final _TreeNodeLayout to;
  final bool isOnActivePath;
  final bool isOnFocusedPath;
  final int? forkTurnIndex;

  const _TreeEdgeLayout({
    required this.from,
    required this.to,
    required this.isOnActivePath,
    required this.isOnFocusedPath,
    required this.forkTurnIndex,
  });

  Offset get start => Offset(from.rect.center.dx, from.rect.bottom);
  Offset get end => Offset(to.rect.center.dx, to.rect.top);

  /// Exact midpoint B(0.5) of the vertical-tangent cubic Bezier curve.
  Offset get bezierMidpoint {
    final p0 = start;
    final p3 = end;
    final midY = (p0.dy + p3.dy) * 0.5;
    final p1 = Offset(p0.dx, midY);
    final p2 = Offset(p3.dx, midY);
    return Offset(
      0.125 * p0.dx + 0.375 * p1.dx + 0.375 * p2.dx + 0.125 * p3.dx,
      0.125 * p0.dy + 0.375 * p1.dy + 0.375 * p2.dy + 0.125 * p3.dy,
    );
  }
}

class _FateTreeGraph {
  final Size canvasSize;
  final List<_TreeNodeLayout> nodes;
  final List<_TreeEdgeLayout> edges;
  final Map<String, _TreeNodeLayout> nodeById;

  const _FateTreeGraph({
    required this.canvasSize,
    required this.nodes,
    required this.edges,
    required this.nodeById,
  });

  static const String originRootId = '__origin_watershed__';
  static const double originWidth = 208;
  static const double originHeight = 64;
  static const double branchWidth = 186;
  static const double branchHeight = 112;
  static const double horizontalGap = 24;
  static const double verticalGap = 56;
  static const double canvasPadding = 28;

  static _FateTreeGraph build({
    required List<ForkBranch> branches,
    required String activeBranchId,
    required String focusedBranchId,
    required double minViewportWidth,
  }) {
    final byId = <String, ForkBranch>{for (final b in branches) b.id: b};
    final childrenByParent = <String, List<ForkBranch>>{originRootId: <ForkBranch>[]};
    for (final b in branches) {
      childrenByParent[b.id] = <ForkBranch>[];
    }

    // Attach each branch to its parent if valid & acyclic; otherwise attach to origin root.
    bool wouldCreateCycle(String candidateId, String parentId) {
      var cursor = parentId;
      final seen = <String>{candidateId};
      while (true) {
        if (seen.contains(cursor)) return true;
        seen.add(cursor);
        final parent = byId[cursor]?.parentBranchId;
        if (parent == null || !byId.containsKey(parent)) return false;
        cursor = parent;
      }
    }

    for (final b in branches) {
      final pid = b.parentBranchId;
      if (pid != null && byId.containsKey(pid) && !wouldCreateCycle(b.id, pid)) {
        childrenByParent[pid]!.add(b);
      } else {
        childrenByParent[originRootId]!.add(b);
      }
    }

    int compareBranches(ForkBranch a, ForkBranch b) {
      final turnA = a.parentTurnIndex ?? -1;
      final turnB = b.parentTurnIndex ?? -1;
      if (turnA != turnB) return turnA.compareTo(turnB);
      return a.updatedAt.compareTo(b.updatedAt);
    }

    for (final list in childrenByParent.values) {
      list.sort(compareBranches);
    }

    // Compute subtree widths bottom-up.
    final subtreeWidth = <String, double>{};
    double measureWidth(String id, Set<String> visited) {
      if (visited.contains(id)) return branchWidth;
      visited.add(id);
      final ownWidth = id == originRootId ? originWidth : branchWidth;
      final kids = childrenByParent[id] ?? const <ForkBranch>[];
      if (kids.isEmpty) {
        subtreeWidth[id] = ownWidth;
        return ownWidth;
      }
      var sum = 0.0;
      for (var i = 0; i < kids.length; i++) {
        if (i > 0) sum += horizontalGap;
        sum += measureWidth(kids[i].id, visited);
      }
      final width = math.max(ownWidth, sum);
      subtreeWidth[id] = width;
      return width;
    }

    final rootTreeWidth = measureWidth(originRootId, <String>{});
    final canvasWidth = math.max(minViewportWidth, rootTreeWidth + canvasPadding * 2);

    // Compute active & focused ancestor edge sets for path highlighting.
    Set<String> buildAncestorEdges(String targetId) {
      final result = <String>{};
      var cursor = targetId;
      final seen = <String>{};
      while (byId.containsKey(cursor) && !seen.contains(cursor)) {
        seen.add(cursor);
        final parentId = byId[cursor]!.parentBranchId;
        final resolvedParent =
            (parentId != null && byId.containsKey(parentId) && !seen.contains(parentId))
                ? parentId
                : originRootId;
        result.add('$resolvedParent->$cursor');
        if (resolvedParent == originRootId) break;
        cursor = resolvedParent;
      }
      return result;
    }

    final activeEdges = buildAncestorEdges(activeBranchId);
    final focusedEdges = buildAncestorEdges(focusedBranchId);

    // Assign node coordinates top-down.
    final nodes = <_TreeNodeLayout>[];
    final nodeById = <String, _TreeNodeLayout>{};
    var maxBottom = 0.0;

    void placeNode(String id, double centerX, double topY, int depth, Set<String> visited) {
      if (visited.contains(id)) return;
      visited.add(id);

      final isRoot = id == originRootId;
      final w = isRoot ? originWidth : branchWidth;
      final h = isRoot ? originHeight : branchHeight;
      final rect = Rect.fromLTWH(centerX - w / 2, topY, w, h);
      final layout = _TreeNodeLayout(
        id: id,
        branch: isRoot ? null : byId[id],
        rect: rect,
        depth: depth,
      );
      nodes.add(layout);
      nodeById[id] = layout;
      if (rect.bottom > maxBottom) {
        maxBottom = rect.bottom;
      }

      final kids = childrenByParent[id] ?? const <ForkBranch>[];
      if (kids.isEmpty) return;

      var totalKidsWidth = 0.0;
      for (var i = 0; i < kids.length; i++) {
        if (i > 0) totalKidsWidth += horizontalGap;
        totalKidsWidth += subtreeWidth[kids[i].id] ?? branchWidth;
      }

      var cursorX = centerX - totalKidsWidth / 2;
      final childTopY = rect.bottom + verticalGap;
      for (final kid in kids) {
        final kw = subtreeWidth[kid.id] ?? branchWidth;
        placeNode(kid.id, cursorX + kw / 2, childTopY, depth + 1, visited);
        cursorX += kw + horizontalGap;
      }
    }

    placeNode(originRootId, canvasWidth / 2, canvasPadding, 0, <String>{});

    final edges = <_TreeEdgeLayout>[];
    for (final entry in childrenByParent.entries) {
      final parentLayout = nodeById[entry.key];
      if (parentLayout == null) continue;
      for (final kid in entry.value) {
        final childLayout = nodeById[kid.id];
        if (childLayout == null) continue;
        final edgeKey = '${parentLayout.id}->${childLayout.id}';
        edges.add(
          _TreeEdgeLayout(
            from: parentLayout,
            to: childLayout,
            isOnActivePath: activeEdges.contains(edgeKey),
            isOnFocusedPath: focusedEdges.contains(edgeKey),
            forkTurnIndex: parentLayout.isOriginRoot ? null : kid.parentTurnIndex,
          ),
        );
      }
    }

    final canvasHeight = math.max(240.0, maxBottom + canvasPadding);
    return _FateTreeGraph(
      canvasSize: Size(canvasWidth, canvasHeight),
      nodes: nodes,
      edges: edges,
      nodeById: nodeById,
    );
  }
}

class _FateTreeSheet extends StatefulWidget {
  final AppController controller;
  final ForkBranch initialActiveBranch;
  final ValueChanged<ForkBranch> onSelectBranch;
  final Future<void> Function(ForkBranch source, int turnIndex) onForkNewWorld;
  final ValueChanged<ForkBranch>? onBranchUpdated;

  const _FateTreeSheet({
    required this.controller,
    required this.initialActiveBranch,
    required this.onSelectBranch,
    required this.onForkNewWorld,
    this.onBranchUpdated,
  });

  @override
  State<_FateTreeSheet> createState() => _FateTreeSheetState();
}

class _FateTreeSheetState extends State<_FateTreeSheet>
    with SingleTickerProviderStateMixin {
  final TransformationController _transformController = TransformationController();
  late final AnimationController _glowController;

  late String _activeBranchId;
  late String _focusedBranchId;
  late int _selectedForkTurnIndex;
  bool _hasCenteredViewport = false;
  bool _isForking = false;

  @override
  void initState() {
    super.initState();
    _activeBranchId = widget.initialActiveBranch.id;
    _focusedBranchId = widget.initialActiveBranch.id;
    _selectedForkTurnIndex = math.max(0, widget.initialActiveBranch.turns.length - 1);

    // One-shot warm terracotta breathing entrance so it feels alive without
    // stalling headless widget tests using pumpAndSettle().
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
  }

  @override
  void dispose() {
    _transformController.dispose();
    _glowController.dispose();
    super.dispose();
  }

  List<ForkBranch> _collectNovelBranches() {
    final persisted = widget.controller.branchesForNovel(widget.initialActiveBranch.novelId);
    final hasActive = persisted.any((b) => b.id == _activeBranchId);
    if (!hasActive && _activeBranchId == widget.initialActiveBranch.id) {
      return [widget.initialActiveBranch, ...persisted];
    }
    return persisted;
  }

  void _centerOnNode(
    _FateTreeGraph graph,
    Size viewportSize,
    String targetNodeId,
  ) {
    final target = graph.nodeById[targetNodeId] ?? graph.nodeById[_FateTreeGraph.originRootId];
    if (target == null) return;
    final desiredX = viewportSize.width / 2 - target.rect.center.dx;
    final minX = math.min(0.0, viewportSize.width - graph.canvasSize.width);
    final clampedX = desiredX.clamp(minX, 0.0);

    final desiredY = math.min(0.0, viewportSize.height * 0.45 - target.rect.center.dy);
    final minY = math.min(0.0, viewportSize.height - graph.canvasSize.height);
    final clampedY = desiredY.clamp(minY, 0.0);

    _transformController.value = Matrix4.identity()
      ..setTranslationRaw(clampedX, clampedY, 0.0);
  }

  void _selectFocusedNode(ForkBranch branch) {
    AppHaptics.selection();
    if (_focusedBranchId == branch.id && branch.id != _activeBranchId) {
      // Tapping an already-focused non-active world card enters it right away.
      _enterBranch(branch);
      return;
    }
    setState(() {
      _focusedBranchId = branch.id;
      _selectedForkTurnIndex = math.max(0, branch.turns.length - 1);
    });
  }

  void _enterBranch(ForkBranch branch) {
    AppHaptics.milestone();
    Navigator.of(context).pop();
    widget.onSelectBranch(branch);
  }

  Future<void> _triggerFork(ForkBranch source, int turnIndex) async {
    if (_isForking || source.turns.isEmpty) return;
    setState(() => _isForking = true);
    try {
      AppHaptics.milestone();
      final safeTurn = turnIndex.clamp(0, source.turns.length - 1);
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onForkNewWorld(source, safeTurn);
    } finally {
      if (mounted) {
        setState(() => _isForking = false);
      }
    }
  }

  Future<void> _renameBranch(
    BuildContext context,
    PaperThemeMode theme,
    ForkBranch target,
  ) async {
    final trimmed = await showDialog<String>(
      context: context,
      builder: (_) => _RenameBranchDialog(
        initialTitle: target.title,
        theme: theme,
      ),
    );
    if (trimmed == null || !mounted) return;

    AppHaptics.tap();
    final renamed = target.copyWith(
      title: trimmed,
      updatedAt: DateTime.now(),
    );
    await widget.controller.saveBranch(renamed);
    if (!mounted) return;
    widget.onBranchUpdated?.call(renamed);
  }

  Future<void> _confirmAndDelete(
    BuildContext context,
    PaperThemeMode theme,
    ForkBranch target,
    List<ForkBranch> allBranches,
  ) async {
    final directChildren =
        allBranches.where((b) => b.parentBranchId == target.id).toList(growable: false);
    final remaining =
        allBranches.where((b) => b.id != target.id).toList(growable: false);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: theme.paperBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: theme.inkSecondary.withValues(alpha: 0.18)),
          ),
          title: Row(
            children: [
              const Icon(Icons.delete_outline_rounded, color: Color(0xFFC84B31), size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '删除平行世界？',
                  style: StoryTypography.serifTitle(
                    size: 16.5,
                    color: theme.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            directChildren.isEmpty
                ? '确认永久移除「${target.title}」（已推演 ${target.turns.length} 幕）？该操作无法撤销。'
                : '确认移除「${target.title}」？其下方的 ${directChildren.length} 条子世界线将自动平滑提升挂载至上级节点，不会丢失剧情。',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.6,
              color: theme.inkSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(foregroundColor: theme.inkSecondary),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC84B31),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('确认删除'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    AppHaptics.tap();
    final deletingActive = target.id == _activeBranchId;
    await widget.controller.deleteBranch(target.id);
    if (!mounted) return;

    final updatedList = _collectNovelBranches();
    if (deletingActive && remaining.isNotEmpty) {
      final fallback = updatedList.firstWhere(
        (b) => b.id == remaining.first.id,
        orElse: () => updatedList.first,
      );
      setState(() {
        _activeBranchId = fallback.id;
        _focusedBranchId = fallback.id;
        _selectedForkTurnIndex = math.max(0, fallback.turns.length - 1);
      });
      widget.onSelectBranch(fallback);
    } else if (updatedList.isNotEmpty) {
      final nextFocus = updatedList.firstWhere(
        (b) => b.id == _activeBranchId,
        orElse: () => updatedList.first,
      );
      setState(() {
        _focusedBranchId = nextFocus.id;
        _selectedForkTurnIndex = math.max(0, nextFocus.turns.length - 1);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final theme = widget.controller.paperTheme;
        final branches = _collectNovelBranches();
        final byId = <String, ForkBranch>{for (final b in branches) b.id: b};

        final activeBranch = byId[_activeBranchId] ??
            (branches.isNotEmpty ? branches.first : widget.initialActiveBranch);
        final focusedBranch = byId[_focusedBranchId] ?? activeBranch;
        final safeForkIndex = focusedBranch.turns.isEmpty
            ? 0
            : _selectedForkTurnIndex.clamp(0, focusedBranch.turns.length - 1);

        final maxHeight = MediaQuery.sizeOf(context).height * 0.88;
        final isFocusedActive = focusedBranch.id == activeBranch.id;
        final canDeleteFocused = branches.length > 1 &&
            widget.controller.branches.any((b) => b.id == focusedBranch.id);

        return SafeArea(
          top: false,
          child: SizedBox(
            height: maxHeight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 14, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: theme.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: theme.accent.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Icon(
                          Icons.account_tree_rounded,
                          color: theme.accent,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '平行世界命运图谱',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: StoryTypography.serifTitle(
                                size: 17,
                                color: theme.inkPrimary,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '拖拽缩放探索星图 · 点选世界切换或裂变新线',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: theme.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: theme.cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: theme.hairline),
                        ),
                        child: Text(
                          '${branches.length} 条世界线',
                          style: StoryTypography.numericLabel(
                            size: 11,
                            color: theme.inkSecondary,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Upper zone: Interactive Fate Tree Star Map
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.isDark
                            ? const Color(0xFF15181E)
                            : theme.elevatedSurface.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: theme.inkSecondary.withValues(alpha: theme.isDark ? 0.18 : 0.14),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(19),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final viewportSize = Size(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            );
                            final graph = _FateTreeGraph.build(
                              branches: branches,
                              activeBranchId: activeBranch.id,
                              focusedBranchId: focusedBranch.id,
                              minViewportWidth: viewportSize.width,
                            );

                            if (!_hasCenteredViewport) {
                              _hasCenteredViewport = true;
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) {
                                  _centerOnNode(graph, viewportSize, activeBranch.id);
                                }
                              });
                            }

                            return Stack(
                              children: [
                                InteractiveViewer(
                                  transformationController: _transformController,
                                  constrained: false,
                                  minScale: 0.55,
                                  maxScale: 1.75,
                                  boundaryMargin: const EdgeInsets.all(64),
                                  child: SizedBox(
                                    width: graph.canvasSize.width,
                                    height: graph.canvasSize.height,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Positioned.fill(
                                          child: CustomPaint(
                                            painter: _FateTreeCanvasPainter(
                                              graph: graph,
                                              theme: theme,
                                            ),
                                          ),
                                        ),

                                        // Edge fork-turn badges
                                        for (final edge in graph.edges)
                                          if (edge.forkTurnIndex != null)
                                            Positioned(
                                              left: edge.bezierMidpoint.dx - 42,
                                              top: edge.bezierMidpoint.dy - 11,
                                              width: 84,
                                              height: 22,
                                              child: Center(
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: theme.paperBg,
                                                    borderRadius: BorderRadius.circular(10),
                                                    border: Border.all(
                                                      color: edge.isOnActivePath
                                                          ? theme.accent.withValues(alpha: 0.65)
                                                          : theme.inkSecondary.withValues(alpha: 0.28),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '第 ${edge.forkTurnIndex! + 1} 幕裂变',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: StoryTypography.numericLabel(
                                                      size: 9.5,
                                                      weight: FontWeight.w700,
                                                      color: edge.isOnActivePath
                                                          ? theme.accent
                                                          : theme.inkSecondary,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),

                                        // Nodes
                                        for (final node in graph.nodes)
                                          Positioned.fromRect(
                                            rect: node.rect,
                                            child: node.isOriginRoot
                                                ? _OriginWatershedCard(
                                                    chapterTitle: activeBranch.chapterTitle,
                                                    theme: theme,
                                                  )
                                                : _BranchNodeCard(
                                                    branch: node.branch!,
                                                    theme: theme,
                                                    isActive: node.branch!.id == activeBranch.id,
                                                    isFocused: node.branch!.id == focusedBranch.id,
                                                    glowAnimation: _glowController,
                                                    onTap: () => _selectFocusedNode(node.branch!),
                                                  ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),

                                // Subtle recenter button on top-right of canvas
                                Positioned(
                                  right: 10,
                                  top: 10,
                                  child: PressableScale(
                                    onTap: () {
                                      AppHaptics.selection();
                                      _centerOnNode(graph, viewportSize, focusedBranch.id);
                                    },
                                    child: Tooltip(
                                      message: '定位居中当前节点',
                                      child: Container(
                                        padding: const EdgeInsets.all(7),
                                        decoration: BoxDecoration(
                                          color: theme.cardBg.withValues(alpha: 0.92),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: theme.hairline),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: theme.isDark ? 0.35 : 0.08,
                                              ),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Icon(
                                          Icons.center_focus_strong_rounded,
                                          size: 16,
                                          color: theme.inkPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Lower zone: Focused node inspector & action dock
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  child: _NodeInspectorDock(
                    focusedBranch: focusedBranch,
                    parentBranch: focusedBranch.parentBranchId != null
                        ? byId[focusedBranch.parentBranchId!]
                        : null,
                    isActive: isFocusedActive,
                    canDelete: canDeleteFocused,
                    selectedForkTurnIndex: safeForkIndex,
                    isForking: _isForking,
                    theme: theme,
                    onSelectForkTurn: (idx) {
                      AppHaptics.selection();
                      setState(() => _selectedForkTurnIndex = idx);
                    },
                    onEnterBranch: () => _enterBranch(focusedBranch),
                    onForkNewWorld: () => _triggerFork(focusedBranch, safeForkIndex),
                    onRenameBranch: () => _renameBranch(context, theme, focusedBranch),
                    onDeleteBranch: () =>
                        _confirmAndDelete(context, theme, focusedBranch, branches),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FateTreeCanvasPainter extends CustomPainter {
  final _FateTreeGraph graph;
  final PaperThemeMode theme;

  const _FateTreeCanvasPainter({
    required this.graph,
    required this.theme,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle constellation dot-grid paper background
    final dotPaint = Paint()
      ..color = theme.inkSecondary.withValues(alpha: theme.isDark ? 0.11 : 0.09)
      ..style = PaintingStyle.fill;
    const step = 28.0;
    for (var y = 14.0; y < size.height; y += step) {
      for (var x = 14.0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    // 2. Smooth vertical-tangent cubic Bezier edges
    for (final edge in graph.edges) {
      final p0 = edge.start;
      final p3 = edge.end;
      final midY = (p0.dy + p3.dy) * 0.5;
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..cubicTo(p0.dx, midY, p3.dx, midY, p3.dx, p3.dy);

      if (edge.isOnActivePath) {
        final glowPaint = Paint()
          ..color = theme.accent.withValues(alpha: theme.isDark ? 0.28 : 0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, glowPaint);

        final linePaint = Paint()
          ..color = theme.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, linePaint);
      } else if (edge.isOnFocusedPath) {
        final linePaint = Paint()
          ..color = theme.accent.withValues(alpha: 0.58)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.9
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, linePaint);
      } else {
        final linePaint = Paint()
          ..color = theme.inkSecondary.withValues(alpha: theme.isDark ? 0.36 : 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, linePaint);
      }

      // Anchor dots at start & end
      final anchorColor = edge.isOnActivePath
          ? theme.accent
          : theme.inkSecondary.withValues(alpha: 0.45);
      canvas.drawCircle(p0, 3.2, Paint()..color = theme.paperBg);
      canvas.drawCircle(p0, 2.2, Paint()..color = anchorColor);
      canvas.drawCircle(p3, 3.2, Paint()..color = theme.paperBg);
      canvas.drawCircle(p3, 2.4, Paint()..color = anchorColor);
    }
  }

  @override
  bool shouldRepaint(covariant _FateTreeCanvasPainter oldDelegate) {
    return oldDelegate.graph != graph || oldDelegate.theme != theme;
  }
}

class _OriginWatershedCard extends StatelessWidget {
  final String chapterTitle;
  final PaperThemeMode theme;

  const _OriginWatershedCard({
    required this.chapterTitle,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final displayTitle =
        chapterTitle.trim().isEmpty ? '原著起点章节' : chapterTitle.trim();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: theme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.accent.withValues(alpha: 0.42),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: theme.isDark ? 0.32 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: theme.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              Icons.menu_book_rounded,
              size: 16,
              color: theme.accent,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '原著分水岭',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: theme.accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: StoryTypography.serifTitle(
                    size: 12.5,
                    color: theme.inkPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BranchNodeCard extends StatelessWidget {
  final ForkBranch branch;
  final PaperThemeMode theme;
  final bool isActive;
  final bool isFocused;
  final Animation<double> glowAnimation;
  final VoidCallback onTap;

  const _BranchNodeCard({
    required this.branch,
    required this.theme,
    required this.isActive,
    required this.isFocused,
    required this.glowAnimation,
    required this.onTap,
  });

  String _stateDigest() {
    final st = branch.latestState;
    if (st != null) {
      final base = st.protagonistStatus.trim();
      if (st.characters.isNotEmpty) {
        final top = st.characters.first;
        final sign = top.affinity > 0 ? '+' : '';
        return '$base · ${top.name} $sign${top.affinity}';
      }
      return base;
    }
    if (branch.turns.isNotEmpty) {
      final act = branch.turns.last.userAction.trim();
      return act.isEmpty ? '已推演 ${branch.turns.length} 幕' : act;
    }
    return '分水岭启程 · 待抉择';
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return PressableScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: AnimatedBuilder(
        animation: glowAnimation,
        builder: (context, child) {
          final pulse = disableAnim
              ? 1.0
              : Curves.easeOutCubic.transform(glowAnimation.value);
          return Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: isActive
                  ? Color.alphaBlend(
                      theme.accent.withValues(alpha: theme.isDark ? 0.14 : 0.07),
                      theme.cardBg,
                    )
                  : isFocused
                      ? Color.alphaBlend(
                          theme.accent.withValues(alpha: theme.isDark ? 0.08 : 0.04),
                          theme.cardBg,
                        )
                      : theme.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isActive
                    ? theme.accent
                    : isFocused
                        ? theme.accent.withValues(alpha: 0.65)
                        : theme.inkSecondary.withValues(
                            alpha: theme.isDark ? 0.22 : 0.18,
                          ),
                width: isActive ? 1.7 : (isFocused ? 1.35 : 1.0),
              ),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: theme.accent.withValues(
                          alpha: (theme.isDark ? 0.34 : 0.24) * pulse,
                        ),
                        blurRadius: 14 * pulse,
                        spreadRadius: 1.5 * pulse,
                      ),
                      BoxShadow(
                        color: theme.accent.withValues(
                          alpha: (theme.isDark ? 0.16 : 0.11) * pulse,
                        ),
                        blurRadius: 26 * pulse,
                        spreadRadius: 4 * pulse,
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: theme.isDark ? 0.3 : 0.05,
                        ),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
            ),
            child: child,
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    branch.title.trim().isEmpty ? '平行世界' : branch.title.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: StoryTypography.serifTitle(
                      size: 13.5,
                      color: theme.inkPrimary,
                    ),
                  ),
                ),
                if (isActive) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.accent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      '当前所在',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ] else if (isFocused) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '已选中',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: theme.accent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.elevatedSurface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '已推演 ${branch.turns.length} 幕',
                    style: StoryTypography.numericLabel(
                      size: 10.5,
                      color: theme.inkSecondary,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                if (!branch.isRootBranch && branch.parentTurnIndex != null)
                  Flexible(
                    child: Text(
                      '↳ 支线',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: theme.accent.withValues(alpha: 0.9),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: Text(
                      '主干线',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: theme.inkSecondary.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Icon(
                  branch.latestState != null
                      ? Icons.auto_awesome_rounded
                      : Icons.notes_rounded,
                  size: 12,
                  color: isActive ? theme.accent : theme.inkSecondary,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _stateDigest(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: theme.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NodeInspectorDock extends StatelessWidget {
  final ForkBranch focusedBranch;
  final ForkBranch? parentBranch;
  final bool isActive;
  final bool canDelete;
  final int selectedForkTurnIndex;
  final bool isForking;
  final PaperThemeMode theme;
  final ValueChanged<int> onSelectForkTurn;
  final VoidCallback onEnterBranch;
  final VoidCallback onForkNewWorld;
  final VoidCallback onRenameBranch;
  final VoidCallback onDeleteBranch;

  const _NodeInspectorDock({
    required this.focusedBranch,
    required this.parentBranch,
    required this.isActive,
    required this.canDelete,
    required this.selectedForkTurnIndex,
    required this.isForking,
    required this.theme,
    required this.onSelectForkTurn,
    required this.onEnterBranch,
    required this.onForkNewWorld,
    required this.onRenameBranch,
    required this.onDeleteBranch,
  });

  String _lineageSummary() {
    if (focusedBranch.isRootBranch) {
      return '原著分水岭直系 · 共 ${focusedBranch.turns.length} 幕';
    }
    final parentName = parentBranch?.title ?? '上级世界';
    final turnLabel = focusedBranch.parentTurnIndex != null
        ? '第 ${focusedBranch.parentTurnIndex! + 1} 幕'
        : '分叉点';
    return '裂变自「$parentName」$turnLabel · 共 ${focusedBranch.turns.length} 幕';
  }

  @override
  Widget build(BuildContext context) {
    final latestState = focusedBranch.latestState;
    final hasTurns = focusedBranch.turns.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: theme.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isActive
              ? theme.accent.withValues(alpha: 0.4)
              : theme.inkSecondary.withValues(alpha: 0.16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: theme.isDark ? 0.32 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            focusedBranch.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: StoryTypography.serifTitle(
                              size: 15,
                              color: theme.inkPrimary,
                            ),
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.accent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '当前世界',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: theme.accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _lineageSummary(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: '重命名世界线',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: const EdgeInsets.all(6),
                onPressed: isForking ? null : onRenameBranch,
                icon: Icon(
                  Icons.edit_outlined,
                  size: 19,
                  color: theme.inkSecondary,
                ),
              ),
              if (canDelete) ...[
                const SizedBox(width: 2),
                IconButton(
                  tooltip: '删除此世界线',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  padding: const EdgeInsets.all(6),
                  onPressed: isForking ? null : onDeleteBranch,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: const Color(0xFFC84B31).withValues(alpha: 0.9),
                  ),
                ),
              ],
            ],
          ),

          if (latestState != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: theme.elevatedSurface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '⚡ ${latestState.protagonistStatus}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: theme.inkPrimary,
                    ),
                  ),
                ),
                for (final c in latestState.characters.take(2))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.paperBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: theme.hairline),
                    ),
                    child: Text(
                      '${c.name} ${c.affinity > 0 ? '+${c.affinity}' : '${c.affinity}'}',
                      style: StoryTypography.numericLabel(
                        size: 11,
                        color: c.affinity >= 0
                            ? Colors.green.shade600
                            : const Color(0xFFC84B31),
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],

          if (focusedBranch.turns.length > 1) ...[
            const SizedBox(height: 9),
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: focusedBranch.turns.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final selected = idx == selectedForkTurnIndex;
                  return PressableScale(
                    onTap: () => onSelectForkTurn(idx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: selected
                            ? theme.accent.withValues(alpha: 0.16)
                            : theme.paperBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? theme.accent
                              : theme.inkSecondary.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          '第 ${idx + 1} 幕',
                          style: StoryTypography.numericLabel(
                            size: 11,
                            weight: FontWeight.w700,
                            color: selected ? theme.accent : theme.inkSecondary,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          const SizedBox(height: 10),
          Row(
            children: [
              if (!isActive) ...[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: isForking ? null : onEnterBranch,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.login_rounded, size: 16),
                    label: const Text(
                      '进入此世界',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: (!hasTurns || isForking) ? null : onForkNewWorld,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.accent,
                      side: BorderSide(
                        color: hasTurns
                            ? theme.accent.withValues(alpha: 0.45)
                            : theme.inkSecondary.withValues(alpha: 0.2),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.call_split_rounded, size: 16),
                    label: Text(
                      hasTurns ? '裂变新世界' : '暂无可裂变幕',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ] else ...[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: (!hasTurns || isForking) ? null : onForkNewWorld,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.call_split_rounded, size: 17),
                    label: Text(
                      hasTurns
                          ? '从第 ${selectedForkTurnIndex + 1} 幕裂变新平行世界'
                          : '推演至少一幕后可裂变新平行世界',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RenameBranchDialog extends StatefulWidget {
  final String initialTitle;
  final PaperThemeMode theme;

  const _RenameBranchDialog({
    required this.initialTitle,
    required this.theme,
  });

  @override
  State<_RenameBranchDialog> createState() => _RenameBranchDialogState();
}

class _RenameBranchDialogState extends State<_RenameBranchDialog> {
  late final TextEditingController _textController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialTitle);
    if (widget.initialTitle.trim().isEmpty) {
      _errorText = '世界线名称不能为空';
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _handleChanged(String value) {
    final nextError = value.trim().isEmpty ? '世界线名称不能为空' : null;
    if (nextError != _errorText) {
      setState(() => _errorText = nextError);
    }
  }

  void _submit() {
    final trimmed = _textController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = '世界线名称不能为空');
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final isBlank = _textController.text.trim().isEmpty;

    return AlertDialog(
      backgroundColor: theme.paperBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.inkSecondary.withValues(alpha: 0.18)),
      ),
      title: Row(
        children: [
          Icon(Icons.edit_outlined, color: theme.accent, size: 21),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '重命名平行世界',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: StoryTypography.serifTitle(
                size: 16.5,
                color: theme.inkPrimary,
              ),
            ),
          ),
        ],
      ),
      content: TextField(
        controller: _textController,
        autofocus: true,
        maxLines: 1,
        maxLength: 36,
        textInputAction: TextInputAction.done,
        onChanged: _handleChanged,
        onSubmitted: (_) => _submit(),
        style: TextStyle(
          fontSize: 14.5,
          color: theme.inkPrimary,
        ),
        decoration: InputDecoration(
          hintText: '输入平行世界名称',
          hintStyle: TextStyle(
            fontSize: 13.5,
            color: theme.inkSecondary.withValues(alpha: 0.7),
          ),
          errorText: _errorText,
          counterStyle: TextStyle(
            fontSize: 11,
            color: theme.inkSecondary,
          ),
          filled: true,
          fillColor: theme.cardBg,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
            borderSide: BorderSide(color: theme.accent, width: 1.4),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: theme.inkSecondary),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: isBlank ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: theme.accent,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
