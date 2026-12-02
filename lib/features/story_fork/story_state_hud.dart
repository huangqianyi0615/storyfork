import 'package:material_ui/material_ui.dart';
import '../../core/theme/storyfork_theme.dart';
import '../../models/story_models.dart';

class StoryStateHud extends StatefulWidget {
  final StoryState state;
  final PaperThemeMode theme;

  const StoryStateHud({
    super.key,
    required this.state,
    required this.theme,
  });

  @override
  State<StoryStateHud> createState() => _StoryStateHudState();
}

class _StoryStateHudState extends State<StoryStateHud> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final st = widget.state;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      decoration: BoxDecoration(
        color: t.cardBg.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.accent.withValues(alpha: 0.28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: t.isDark ? 0.3 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: t.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '⚡ 实时局势',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: t.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      st.location.isEmpty
                          ? st.protagonistStatus
                          : '${st.protagonistStatus} · ${st.location}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: t.inkPrimary,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: t.inkSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (st.assets.isNotEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final item in st.assets)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: t.paperBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: t.inkSecondary.withValues(alpha: 0.2)),
                            ),
                            child: Text(
                              '✦ $item',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: t.inkPrimary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (st.characters.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in st.characters) _buildCharacterPill(t, c),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCharacterPill(PaperThemeMode t, CharacterStatus c) {
    final isPositive = c.delta > 0;
    final isNegative = c.delta < 0;
    final deltaColor = isPositive
        ? Colors.green.shade600
        : isNegative
            ? const Color(0xFFC84B31)
            : t.inkSecondary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: t.paperBg.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: (isNegative || isPositive ? deltaColor : t.inkSecondary).withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            c.name,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: t.inkPrimary,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            c.attitude,
            style: TextStyle(fontSize: 11.5, color: t.inkSecondary),
          ),
          if (c.delta != 0) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: deltaColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                c.delta > 0 ? '+${c.delta}' : '${c.delta}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: deltaColor,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
