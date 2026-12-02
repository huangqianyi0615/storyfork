import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/app_haptics.dart';
import '../../core/theme/storyfork_theme.dart';
import '../../models/story_models.dart';
import '../../services/ai_story_service.dart';
import '../../services/story_exporter.dart';
import '../settings/api_settings_sheet.dart';
import 'branch_timeline_sheet.dart';
import 'export_branch_sheet.dart';
import 'fate_tree_sheet.dart';
import 'story_state_hud.dart';

class StoryForkScreen extends StatefulWidget {
  final AppController controller;
  final ForkBranch initialBranch;
  final AiStoryService? aiService;

  const StoryForkScreen({
    super.key,
    required this.controller,
    required this.initialBranch,
    this.aiService,
  });

  @override
  State<StoryForkScreen> createState() => _StoryForkScreenState();
}

class _StoryForkScreenState extends State<StoryForkScreen> {
  final _defaultAiService = AiStoryService();
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  late ForkBranch _branch;
  bool _isStreaming = false;
  bool _showExcerpt = false;
  bool _choicesExpanded = true;
  String _pendingAction = '';
  String _streamingRaw = '';
  String? _errorMessage;
  String? _lastFailedAction;
  bool _lastFailedWasRegenerate = false;
  ForkTurn? _regeneratingStashedTurn;
  StreamSubscription<String>? _subscription;

  AiStoryService get _aiService => widget.aiService ?? _defaultAiService;

  static const List<String> _starterChoices = [
    '直接掀桌子硬刚，拒绝原著里的憋屈剧情',
    '不动声色套话，先摸清对方藏在暗处的底牌',
    '反手抢走原著主角的机缘，让剧情彻底失控',
  ];

  static const List<({String tag, IconData icon, Color tint})> _archetypes = [
    (tag: '硬刚', icon: Icons.local_fire_department_rounded, tint: Color(0xFFC84B31)),
    (tag: '智取', icon: Icons.explore_rounded, tint: Color(0xFF34678C)),
    (tag: '变数', icon: Icons.auto_awesome_rounded, tint: Color(0xFFB57C28)),
  ];

  @override
  void initState() {
    super.initState();
    _branch = widget.initialBranch;
    if (_branch.turns.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        final position = _scrollController.position;
        if (position.maxScrollExtent > 420) {
          _scrollController.animateTo(
            position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<String> get _currentChoices =>
      _branch.turns.isEmpty ? _starterChoices : _branch.turns.last.choices;

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _restoreInputIfEmpty(String action) {
    if (_inputController.text.trim().isEmpty && action.isNotEmpty) {
      _inputController.text = action;
      _inputController.selection = TextSelection.collapsed(
        offset: action.length,
      );
    }
  }

  void _handleStreamFailure(String message) {
    if (!mounted || !_isStreaming) return;
    final failedAction = _pendingAction;
    final stashedTurn = _regeneratingStashedTurn;
    _subscription = null;
    setState(() {
      _isStreaming = false;
      _lastFailedAction = failedAction.isNotEmpty ? failedAction : null;
      _lastFailedWasRegenerate = stashedTurn != null;
      _pendingAction = '';
      _streamingRaw = '';
      _regeneratingStashedTurn = null;
      if (stashedTurn != null) {
        _branch = _branch.copyWith(
          turns: [..._branch.turns, stashedTurn],
        );
      }
      _errorMessage = message;
    });
    _restoreInputIfEmpty(failedAction);
  }

  Future<void> _submitAction(String rawAction, {ForkTurn? stashedTurn}) async {
    final action = rawAction.trim();
    if (action.isEmpty || _isStreaming) return;

    _inputController.clear();
    setState(() {
      if (stashedTurn != null && _branch.turns.isNotEmpty) {
        _branch = _branch.copyWith(
          turns: _branch.turns.sublist(0, _branch.turns.length - 1),
        );
      }
      _regeneratingStashedTurn = stashedTurn;
      _isStreaming = true;
      _pendingAction = action;
      _streamingRaw = '';
      _errorMessage = null;
      _lastFailedAction = null;
      _lastFailedWasRegenerate = false;
    });
    _scrollToBottom();

    await _subscription?.cancel();
    if (!mounted) return;
    _subscription = _aiService
        .streamNextTurn(
          config: widget.controller.apiConfig,
          branch: _branch,
          userAction: action,
        )
        .listen(
      (accumulated) {
        if (!mounted || !_isStreaming) return;
        setState(() => _streamingRaw = accumulated);
        _scrollToBottom();
      },
      onError: (Object err) {
        _handleStreamFailure(err.toString().replaceFirst('Exception: ', ''));
      },
      onDone: () {
        if (!mounted || !_isStreaming) return;
        _subscription = null;
        if (_streamingRaw.trim().isEmpty) {
          _handleStreamFailure('模型未返回有效内容，请检查接口配置后重试。');
          return;
        }
        final parsed = AiStoryService.parseResponse(_streamingRaw);
        final newTurn = ForkTurn(
          userAction: _pendingAction,
          narrative: parsed.narrative,
          choices: parsed.choices,
          storyState: parsed.storyState,
          createdAt: DateTime.now(),
        );
        final updated = _branch.copyWith(
          turns: [..._branch.turns, newTurn],
          updatedAt: DateTime.now(),
        );
        setState(() {
          _branch = updated;
          _isStreaming = false;
          _pendingAction = '';
          _streamingRaw = '';
          _regeneratingStashedTurn = null;
          _lastFailedAction = null;
          _lastFailedWasRegenerate = false;
        });
        widget.controller.saveBranch(updated);
        _scrollToBottom();
      },
      cancelOnError: true,
    );
  }

  void _stopStreaming() {
    if (!_isStreaming) return;
    final sub = _subscription;
    _subscription = null;
    final stoppedAction = _pendingAction;
    final stashedTurn = _regeneratingStashedTurn;
    setState(() {
      _isStreaming = false;
      _pendingAction = '';
      _streamingRaw = '';
      _regeneratingStashedTurn = null;
      if (stashedTurn != null) {
        _branch = _branch.copyWith(
          turns: [..._branch.turns, stashedTurn],
        );
      }
    });
    _restoreInputIfEmpty(stoppedAction);
    unawaited(sub?.cancel());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('已停止本次推演'),
        ),
      );
  }

  void _retryLastFailedAction() {
    final failedAction = _lastFailedAction;
    if (failedAction == null || failedAction.isEmpty || _isStreaming) return;
    if (_lastFailedWasRegenerate && _branch.turns.isNotEmpty) {
      _regenerateLastTurn();
      return;
    }
    _submitAction(failedAction);
  }

  void _regenerateLastTurn() {
    if (_branch.turns.isEmpty || _isStreaming) return;
    final lastTurn = _branch.turns.last;
    _submitAction(lastTurn.userAction, stashedTurn: lastTurn);
  }

  void _undoLastTurn() {
    if (_branch.turns.isEmpty || _isStreaming) return;
    final updated = _branch.copyWith(
      turns: _branch.turns.sublist(0, _branch.turns.length - 1),
      updatedAt: DateTime.now(),
    );
    setState(() {
      _branch = updated;
      _errorMessage = null;
      _lastFailedAction = null;
      _lastFailedWasRegenerate = false;
    });
    widget.controller.saveBranch(updated);
  }

  void _openTimelineSheet() {
    if (_branch.turns.isEmpty || _isStreaming) return;
    showBranchTimelineSheet(
      context: context,
      branch: _branch,
      theme: widget.controller.paperTheme,
      onRewindToTurn: _rewindToTurn,
    );
  }

  void _openFateTreeSheet() {
    if (_isStreaming) return;
    AppHaptics.selection();
    showFateTreeSheet(
      context: context,
      controller: widget.controller,
      activeBranch: _branch,
      onSelectBranch: _switchToBranch,
      onForkNewWorld: _forkNewWorldFromTurn,
      onBranchUpdated: _handleBranchUpdated,
    );
  }

  void _handleBranchUpdated(ForkBranch updated) {
    if (!mounted) return;
    if (updated.id == _branch.id) {
      setState(() {
        _branch = updated;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('已重命名为「${updated.title}」'),
          ),
        );
    }
  }

  void _switchToBranch(ForkBranch target) {
    if (_isStreaming) return;
    if (target.id == _branch.id) return;
    setState(() {
      _branch = target;
      _errorMessage = null;
      _lastFailedAction = null;
      _lastFailedWasRegenerate = false;
      _showExcerpt = false;
    });
    _scrollToBottom();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已切换至平行世界「${target.title}」'),
        ),
      );
  }

  Future<void> _forkNewWorldFromTurn(ForkBranch source, int turnIndex) async {
    if (_isStreaming || source.turns.isEmpty) return;
    final safeIndex = turnIndex.clamp(0, source.turns.length - 1);
    final created = await widget.controller.forkBranchFromTurn(source, safeIndex);
    if (!mounted) return;
    AppHaptics.milestone();
    setState(() {
      _branch = created;
      _errorMessage = null;
      _lastFailedAction = null;
      _lastFailedWasRegenerate = false;
    });
    _scrollToBottom();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已从第 ${safeIndex + 1} 幕开辟新平行世界「${created.title}」'),
        ),
      );
  }

  void _rewindToTurn(int turnIndex) {
    if (_isStreaming) return;
    if (turnIndex < 0 || turnIndex >= _branch.turns.length) return;
    final updated = _branch.copyWith(
      turns: _branch.turns.sublist(0, turnIndex + 1),
      updatedAt: DateTime.now(),
    );
    setState(() {
      _branch = updated;
      _errorMessage = null;
      _lastFailedAction = null;
      _lastFailedWasRegenerate = false;
    });
    widget.controller.saveBranch(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已回溯至第 ${turnIndex + 1} 幕'),
      ),
    );
  }

  ({String? title, String? author, Chapter? chapter}) _resolveNovelContext() {
    final matchingNovels = widget.controller.novels.where((n) => n.id == _branch.novelId);
    if (matchingNovels.isEmpty) {
      return (title: null, author: null, chapter: null);
    }
    final novel = matchingNovels.first;
    final chapter = (_branch.chapterIndex >= 0 && _branch.chapterIndex < novel.chapters.length)
        ? novel.chapters[_branch.chapterIndex]
        : null;
    return (title: novel.title, author: novel.author, chapter: chapter);
  }

  Future<void> _copyMarkdownQuick() async {
    if (_branch.turns.isEmpty || _isStreaming) return;
    final ctx = _resolveNovelContext();
    final markdown = StoryExporter.exportToMarkdown(
      branch: _branch,
      novelTitle: ctx.title,
      novelAuthor: ctx.author,
      originalChapter: ctx.chapter,
    );
    await Clipboard.setData(ClipboardData(text: markdown));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已一键复制 Markdown（${_branch.turns.length} 幕 · ${markdown.length} 字）'),
      ),
    );
  }

  void _openExportSheet() {
    if (_branch.turns.isEmpty || _isStreaming) return;
    final ctx = _resolveNovelContext();
    showExportBranchSheet(
      context: context,
      branch: _branch,
      theme: widget.controller.paperTheme,
      novelTitle: ctx.title,
      novelAuthor: ctx.author,
      originalChapter: ctx.chapter,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final theme = widget.controller.paperTheme;
        final fontSize = widget.controller.fontSize;
        final cfg = widget.controller.apiConfig;
        final isDemo = !cfg.isConfigured;
        final isNarrow = MediaQuery.sizeOf(context).width < 410;
        final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
        final novelBranches = widget.controller.branchesForNovel(_branch.novelId);
        final worldCount = novelBranches.any((b) => b.id == _branch.id)
            ? novelBranches.length
            : novelBranches.length + 1;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: theme.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '平行世界 · 偏离 ${_branch.turns.length} 幕',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: theme.accent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _branch.title.trim().isNotEmpty ? _branch.title.trim() : _branch.chapterTitle,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: theme.inkPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '平行世界命运图谱',
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                onPressed: _isStreaming ? null : _openFateTreeSheet,
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      Icons.account_tree_rounded,
                      size: 19,
                      color: worldCount > 1 ? theme.accent : null,
                    ),
                    if (worldCount > 1)
                      Positioned(
                        right: -5,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
                          decoration: BoxDecoration(
                            color: theme.accent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$worldCount',
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_branch.turns.isNotEmpty) ...[
                IconButton(
                  tooltip: '剧情时间线与回溯',
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                  onPressed: _isStreaming ? null : _openTimelineSheet,
                  icon: const Icon(Icons.timeline_rounded, size: 19),
                ),
                IconButton(
                  tooltip: '一键复制 Markdown',
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                  onPressed: _isStreaming ? null : _copyMarkdownQuick,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
                IconButton(
                  tooltip: '导出平行世界 (MD/TXT)',
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                  onPressed: _isStreaming ? null : _openExportSheet,
                  icon: const Icon(Icons.ios_share_rounded, size: 19),
                ),
                IconButton(
                  tooltip: '撤回上一幕',
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                  onPressed: _isStreaming ? null : _undoLastTurn,
                  icon: const Icon(Icons.undo_rounded, size: 19),
                ),
              ],
              Padding(
                padding: EdgeInsets.only(right: isNarrow ? 8 : 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => showApiSettingsSheet(context, widget.controller),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: isNarrow ? 74 : 96),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: isNarrow ? 7 : 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: theme.inkSecondary.withValues(alpha: 0.2)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDemo ? Colors.amber.shade700 : Colors.green.shade600,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              isDemo ? '演示模式' : cfg.model,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: isNarrow ? 11 : 11.5,
                                fontWeight: FontWeight.w600,
                                color: theme.inkPrimary,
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
          body: Column(
            children: [
              if (_branch.latestState != null && !isKeyboardOpen)
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 740),
                    child: StoryStateHud(state: _branch.latestState!, theme: theme),
                  ),
                ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 740),
                    child: ListView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
                      children: [
                        // Transparent original excerpt card
                        Container(
                          decoration: BoxDecoration(
                            color: theme.cardBg.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: theme.inkSecondary.withValues(alpha: 0.16)),
                          ),
                          child: Column(
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => setState(() => _showExcerpt = !_showExcerpt),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                  child: Row(
                                    children: [
                                      Icon(Icons.menu_book_rounded, size: 16, color: theme.accent),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '原著切入锚点（已自动注入前文上下文）',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: theme.inkPrimary,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        _showExcerpt ? Icons.expand_less : Icons.expand_more,
                                        size: 18,
                                        color: theme.inkSecondary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (_showExcerpt)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                                  child: Text(
                                    _branch.originalExcerpt,
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.65,
                                      color: theme.inkSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),

                        if (_branch.turns.isEmpty && !_isStreaming)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: theme.accent.withValues(alpha: 0.25),
                              ),
                              color: theme.accent.withValues(alpha: 0.05),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '命运分叉点已开启',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: theme.inkPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '你正站在原著的转折瞬间。点选下方任意一张命运卡，或直接输入你想干的离谱操作——所有改写只存在这条平行世界里，绝不破坏原著。',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.7,
                                    color: theme.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Narrative timeline
                        for (var i = 0; i < _branch.turns.length; i++) ...[
                          _buildTurnBanner(
                            theme,
                            i + 1,
                            _branch.turns[i].userAction,
                            showForkButton: true,
                            onForkHere: _isStreaming
                                ? null
                                : () => _forkNewWorldFromTurn(_branch, i),
                          ),
                          const SizedBox(height: 14),
                          SelectableText(
                            _branch.turns[i].narrative,
                            style: TextStyle(
                              fontSize: fontSize,
                              height: 1.9,
                              letterSpacing: 0.35,
                              color: theme.inkPrimary,
                            ),
                          ),
                          const SizedBox(height: 28),
                        ],

                        if (_branch.turns.isNotEmpty && !_isStreaming) ...[
                          _buildQuickExportBar(theme),
                          const SizedBox(height: 12),
                        ],

                        if (_isStreaming) ...[
                          _buildTurnBanner(theme, _branch.turns.length + 1, _pendingAction),
                          const SizedBox(height: 14),
                          Text(
                            _streamingRaw.isEmpty
                                ? '世界线正在重构推演…'
                                : '${AiStoryService.visibleNarrativeWhileStreaming(_streamingRaw)} ▍',
                            style: TextStyle(
                              fontSize: fontSize,
                              height: 1.9,
                              letterSpacing: 0.35,
                              color: theme.inkPrimary,
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],

                        if (_errorMessage != null) _buildErrorCard(theme),
                      ],
                    ),
                  ),
                ),
              ),

              // Cinema-grade fate decision dock
              Container(
                decoration: BoxDecoration(
                  color: theme.paperBg,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: theme.isDark ? 0.35 : 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, -4),
                    ),
                  ],
                  border: Border(top: BorderSide(color: theme.inkSecondary.withValues(alpha: 0.14))),
                ),
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 740),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          isKeyboardOpen ? 8 : 6,
                          16,
                          isKeyboardOpen ? 8 : 10,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!_isStreaming && !isKeyboardOpen && _currentChoices.isNotEmpty) ...[
                              _buildChoicesToggleBar(theme),
                              if (_choicesExpanded) ...[
                                const SizedBox(height: 4),
                                for (var i = 0; i < _currentChoices.length; i++)
                                  _buildFateChoiceCard(theme, i, _currentChoices[i]),
                                const SizedBox(height: 2),
                              ] else
                                const SizedBox(height: 6),
                            ],
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _inputController,
                                    enabled: !_isStreaming,
                                    textInputAction: TextInputAction.send,
                                    onSubmitted: _submitAction,
                                    decoration: InputDecoration(
                                      hintText: _isStreaming
                                          ? '平行世界推演中…'
                                          : '或输入你的自由行动，亲手改写命运…',
                                      hintStyle: TextStyle(fontSize: 13.5, color: theme.inkSecondary),
                                      isDense: true,
                                      filled: true,
                                      fillColor: theme.cardBg,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(24),
                                        borderSide: BorderSide.none,
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 12,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Tooltip(
                                  message: _isStreaming ? '停止生成' : '发送行动',
                                  child: FilledButton(
                                    onPressed: _isStreaming
                                        ? _stopStreaming
                                        : () => _submitAction(_inputController.text),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _isStreaming
                                          ? const Color(0xFFC84B31)
                                          : theme.accent,
                                      foregroundColor: Colors.white,
                                      shape: const CircleBorder(),
                                      padding: const EdgeInsets.all(13),
                                    ),
                                    child: Icon(
                                      _isStreaming ? Icons.stop_rounded : Icons.bolt_rounded,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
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

  Widget _buildErrorCard(PaperThemeMode theme) {
    final errorFg = theme.isDark ? const Color(0xFFFF8A80) : Colors.red.shade700;
    final hasRetryAction = _lastFailedAction != null && _lastFailedAction!.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: theme.isDark ? 0.14 : 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.withValues(alpha: theme.isDark ? 0.36 : 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.error_outline_rounded, size: 17, color: errorFg),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _errorMessage!,
                  style: TextStyle(color: errorFg, fontSize: 13, height: 1.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (hasRetryAction)
                FilledButton.tonalIcon(
                  onPressed: _isStreaming ? null : _retryLastFailedAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: errorFg.withValues(alpha: 0.14),
                    foregroundColor: errorFg,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text(
                    '重试',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => showApiSettingsSheet(context, widget.controller),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.inkPrimary,
                  side: BorderSide(color: theme.inkSecondary.withValues(alpha: 0.32)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: Icon(Icons.tune_rounded, size: 15, color: theme.inkSecondary),
                label: const Text(
                  '检查配置',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickExportBar(PaperThemeMode theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.cardBg.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.inkSecondary.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _copyMarkdownQuick,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.inkPrimary,
                    side: BorderSide(color: theme.inkSecondary.withValues(alpha: 0.28)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(Icons.copy_rounded, size: 16, color: theme.accent),
                  label: const Text(
                    '一键复制 Markdown',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                onPressed: _openExportSheet,
                style: FilledButton.styleFrom(
                  backgroundColor: theme.accent.withValues(alpha: 0.14),
                  foregroundColor: theme.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.ios_share_rounded, size: 16),
                label: const Text(
                  '导出文件',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.auto_fix_high_rounded, size: 14, color: theme.inkSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '对第 ${_branch.turns.length} 幕走向不满意？',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.inkSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _regenerateLastTurn,
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.accent,
                  side: BorderSide(color: theme.accent.withValues(alpha: 0.36)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.replay_rounded, size: 15),
                label: const Text(
                  '重新推演',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTurnBanner(
    PaperThemeMode theme,
    int step,
    String action, {
    bool showForkButton = false,
    VoidCallback? onForkHere,
  }) {
    final forkDisabled = onForkHere == null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.cardBg.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: theme.accent, width: 3.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              '第 $step 幕  ',
              style: StoryTypography.numericLabel(
                size: 12.5,
                weight: FontWeight.w800,
                color: theme.accent,
              ),
            ),
          ),
          Expanded(
            child: Text(
              action,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: theme.inkPrimary,
              ),
            ),
          ),
          if (showForkButton) ...[
            const SizedBox(width: 8),
            Opacity(
              opacity: forkDisabled ? 0.42 : 1.0,
              child: PressableScale(
                onTap: onForkHere,
                pressedScale: 0.94,
                child: Tooltip(
                  message: '从第 $step 幕分叉开辟新平行世界',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: theme.accent.withValues(alpha: theme.isDark ? 0.16 : 0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: theme.accent.withValues(alpha: 0.34),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.call_split_rounded,
                          size: 12,
                          color: theme.accent,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '由此分叉',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: theme.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChoicesToggleBar(PaperThemeMode theme) {
    final tooltipText = _choicesExpanded ? '收起命运卡' : '展开命运卡';
    return Tooltip(
      message: tooltipText,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _choicesExpanded = !_choicesExpanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: theme.accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '命运抉择 · ${_currentChoices.length} 项',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: theme.inkSecondary,
                    ),
                  ),
                ),
                Text(
                  _choicesExpanded ? '收起' : '展开',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.inkSecondary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  _choicesExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.keyboard_arrow_up_rounded,
                  size: 18,
                  color: theme.inkSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFateChoiceCard(PaperThemeMode theme, int index, String text) {
    final arch = _archetypes[index % _archetypes.length];
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: theme.cardBg.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _submitAction(text),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: arch.tint.withValues(alpha: 0.28)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: arch.tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(arch.icon, size: 13, color: arch.tint),
                      const SizedBox(width: 4),
                      Text(
                        arch.tag,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: arch.tint,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: theme.inkPrimary,
                    ),
                  ),
                ),
                Icon(Icons.arrow_forward_ios_rounded, size: 13, color: theme.inkSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
