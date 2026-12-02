import 'package:material_ui/material_ui.dart';

import '../../core/theme/storyfork_theme.dart';
import '../../models/story_models.dart';

/// Opens the vertical timeline & rewind bottom sheet for a parallel-world branch.
Future<void> showBranchTimelineSheet({
  required BuildContext context,
  required ForkBranch branch,
  required PaperThemeMode theme,
  required ValueChanged<int> onRewindToTurn,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: theme.paperBg,
    builder: (_) => _BranchTimelineSheet(
      branch: branch,
      theme: theme,
      onRewindToTurn: onRewindToTurn,
    ),
  );
}

/// Extracts a concise single-paragraph summary from a turn's narrative,
/// clipping safely by Unicode runes around [maxChars] characters.
String extractTurnSummary(String narrative, {int maxChars = 60}) {
  final normalized = narrative.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (normalized.isEmpty) {
    return '（本幕暂无正文）';
  }

  final paragraphs = normalized
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty);
  final firstParagraph = paragraphs.isEmpty
      ? normalized
      : paragraphs.first.replaceAll(RegExp(r'\s+'), ' ');

  final runes = firstParagraph.runes.toList(growable: false);
  if (runes.length <= maxChars) {
    return firstParagraph;
  }
  return '${String.fromCharCodes(runes.take(maxChars))}…';
}

class _BranchTimelineSheet extends StatelessWidget {
  final ForkBranch branch;
  final PaperThemeMode theme;
  final ValueChanged<int> onRewindToTurn;

  const _BranchTimelineSheet({
    required this.branch,
    required this.theme,
    required this.onRewindToTurn,
  });

  Future<void> _confirmAndRewind(BuildContext context, int turnIndex) async {
    final droppedCount = branch.turns.length - 1 - turnIndex;
    if (droppedCount <= 0) return;

    final targetStep = turnIndex + 1;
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
              Icon(Icons.history_rounded, color: theme.accent, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '回溯至第 $targetStep 幕？',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: theme.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            '确认后将保留第 1 ~ $targetStep 幕剧情，并截断之后的 $droppedCount 幕推演记录（截断后无法恢复）。',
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
              child: const Text('确认回溯'),
            ),
          ],
        );
      },
    );

    if (confirmed == true && context.mounted) {
      Navigator.of(context).pop();
      onRewindToTurn(turnIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final turns = branch.turns;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.timeline_rounded, color: theme.accent, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '剧情时间线与回溯',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17.5,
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
                      border: Border.all(
                        color: theme.inkSecondary.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Text(
                      '共 ${turns.length} 幕',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: theme.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                branch.chapterTitle.trim().isEmpty
                    ? '可回溯至任意历史节点，截断后续推演重新抉择'
                    : '${branch.chapterTitle.trim()} · 选择历史幕次可一键回溯',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.inkSecondary,
                ),
              ),
              const SizedBox(height: 14),
              if (turns.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: theme.cardBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '尚未开始平行世界推演，暂无可回溯的剧情节点。',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: theme.inkSecondary),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 4),
                    itemCount: turns.length,
                    itemBuilder: (context, index) {
                      final turn = turns[index];
                      final isFirst = index == 0;
                      final isLatest = index == turns.length - 1;
                      return _TimelineTurnTile(
                        turn: turn,
                        index: index,
                        isFirst: isFirst,
                        isLatest: isLatest,
                        theme: theme,
                        onRewindTap: isLatest
                            ? null
                            : () => _confirmAndRewind(context, index),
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

class _TimelineTurnTile extends StatelessWidget {
  final ForkTurn turn;
  final int index;
  final bool isFirst;
  final bool isLatest;
  final PaperThemeMode theme;
  final VoidCallback? onRewindTap;

  const _TimelineTurnTile({
    required this.turn,
    required this.index,
    required this.isFirst,
    required this.isLatest,
    required this.theme,
    required this.onRewindTap,
  });

  @override
  Widget build(BuildContext context) {
    final actionTitle =
        turn.userAction.trim().isEmpty ? '自由行动' : turn.userAction.trim();
    final summary = extractTurnSummary(turn.narrative);
    final affinityChanges = (turn.storyState?.characters ?? const <CharacterStatus>[])
        .where((c) => c.delta != 0)
        .toList(growable: false);
    final lineColor = theme.inkSecondary.withValues(alpha: 0.28);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 2,
                  height: 16,
                  color: isFirst ? Colors.transparent : lineColor,
                ),
                Container(
                  width: isLatest ? 12 : 10,
                  height: isLatest ? 12 : 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isLatest ? theme.accent : theme.paperBg,
                    border: Border.all(
                      color: isLatest ? theme.accent : theme.inkSecondary,
                      width: 2,
                    ),
                    boxShadow: isLatest
                        ? [
                            BoxShadow(
                              color: theme.accent.withValues(alpha: 0.32),
                              blurRadius: 6,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: isLatest ? Colors.transparent : lineColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              margin: EdgeInsets.only(bottom: isLatest ? 2 : 12),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: isLatest
                    ? theme.accent.withValues(alpha: theme.isDark ? 0.14 : 0.08)
                    : theme.cardBg.withValues(alpha: 0.84),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isLatest
                      ? theme.accent.withValues(alpha: 0.52)
                      : theme.inkSecondary.withValues(alpha: 0.18),
                  width: isLatest ? 1.3 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: isLatest
                              ? theme.accent
                              : theme.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '第 ${index + 1} 幕',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isLatest ? Colors.white : theme.accent,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (isLatest)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: theme.accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: theme.accent,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '当前最新',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: theme.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    actionTitle,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                      color: theme.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    summary,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.55,
                      color: theme.inkSecondary,
                    ),
                  ),
                  if (affinityChanges.isNotEmpty) ...[
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in affinityChanges)
                          _AffinityDeltaChip(character: c, theme: theme),
                      ],
                    ),
                  ],
                  if (!isLatest && onRewindTap != null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: onRewindTap,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.accent,
                          side: BorderSide(
                            color: theme.accent.withValues(alpha: 0.45),
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.history_rounded, size: 15),
                        label: const Text(
                          '回溯到此幕',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AffinityDeltaChip extends StatelessWidget {
  final CharacterStatus character;
  final PaperThemeMode theme;

  const _AffinityDeltaChip({
    required this.character,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final isPositive = character.delta > 0;
    final deltaColor =
        isPositive ? Colors.green.shade600 : const Color(0xFFC84B31);
    final deltaLabel =
        isPositive ? '+${character.delta}' : '${character.delta}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: deltaColor.withValues(alpha: theme.isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: deltaColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              character.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: theme.inkPrimary,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            deltaLabel,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: deltaColor,
            ),
          ),
        ],
      ),
    );
  }
}
