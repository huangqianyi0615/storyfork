import 'package:flutter_test/flutter_test.dart';
import 'package:storyfork/models/story_models.dart';
import 'package:storyfork/services/story_exporter.dart';

ForkBranch _buildBranch({
  List<ForkTurn> turns = const [],
}) {
  return ForkBranch(
    id: 'branch_metrics_test',
    novelId: 'novel_metrics_test',
    chapterIndex: 0,
    chapterTitle: '第一章 演武场退婚',
    title: '测试分支',
    originalExcerpt: '原著片段',
    turns: turns,
    updatedAt: DateTime(2026, 11, 29, 0, 50),
  );
}

ForkTurn _buildTurn({
  String userAction = '推演行动',
  String narrative = '',
  List<String> choices = const [],
  StoryState? storyState,
}) {
  return ForkTurn(
    userAction: userAction,
    narrative: narrative,
    choices: choices,
    storyState: storyState,
    createdAt: DateTime(2026, 11, 29, 0, 50),
  );
}

void main() {
  group('StoryExporter.computeBranchMetrics', () {
    test('returns all zeros for an empty branch', () {
      final branch = _buildBranch();

      final metrics = StoryExporter.computeBranchMetrics(branch);

      expect(
        metrics,
        const BranchExportMetrics(
          turnCount: 0,
          totalChars: 0,
          estimatedReadingMinutes: 0,
          characterCount: 0,
          choiceCount: 0,
        ),
      );
      expect(StoryExporter.formatMetricsBadge(branch), '0 幕 · 暂无推演');
    });

    test('aggregates multi-turn Chinese narrative, characters, and choices', () {
      final branch = _buildBranch(
        turns: [
          _buildTurn(
            narrative: '林尘抬手一拍石桌，青石应声碎裂。',
            choices: const ['追问玉佩来历', '转身离去', '索要丹药补偿'],
            storyState: const StoryState(
              protagonistStatus: '炼气四层',
              characters: [
                CharacterStatus(name: '苏清婉', attitude: '惊怒'),
                CharacterStatus(name: '赵玄', attitude: '赞赏'),
                CharacterStatus(name: '小舟', attitude: '围观'),
              ],
            ),
          ),
          _buildTurn(
            narrative: '玉佩浮现暗红裂纹，满座哗然。',
            choices: const ['逼问幕后黑手', '趁乱离开'],
            storyState: const StoryState(
              protagonistStatus: '掌握主动',
              characters: [
                CharacterStatus(name: '苏清婉', attitude: '惨白'),
                CharacterStatus(name: '赵玄', attitude: '肃然起敬'),
              ],
            ),
          ),
        ],
      );

      final metrics = StoryExporter.computeBranchMetrics(branch);

      // 16 + 14 = 30 runes
      expect(metrics.turnCount, 2);
      expect(metrics.totalChars, 30);
      expect(metrics.estimatedReadingMinutes, 1);
      expect(metrics.characterCount, 2);
      expect(metrics.choiceCount, 5);
      expect(
        StoryExporter.formatMetricsBadge(branch),
        '2 幕 · 30 字 · 约 1 分钟',
      );
    });

    test('strips all whitespace characters and counts Unicode runes accurately', () {
      final branch = _buildBranch(
        turns: [
          _buildTurn(
            narrative: '  青云宗\t演武场\r\n\n\u3000风声猎猎\u00A0🔥 ',
          ),
          _buildTurn(
            narrative: '   \t\r\n\u3000\u00A0  ',
          ),
        ],
      );

      final metrics = StoryExporter.computeBranchMetrics(branch);

      // '青云宗演武场风声猎猎🔥' => 10 CJK chars + 1 emoji rune = 11 runes
      expect(metrics.turnCount, 2);
      expect(metrics.totalChars, 11);
      expect(metrics.estimatedReadingMinutes, 1);
      expect(
        StoryExporter.formatMetricsBadge(branch),
        '2 幕 · 11 字 · 约 1 分钟',
      );
    });

    test('calculates estimatedReadingMinutes ceiling boundaries at 450 chars/min', () {
      int minutesForChars(int count) {
        final branch = _buildBranch(
          turns: [_buildTurn(narrative: '字' * count)],
        );
        return StoryExporter.computeBranchMetrics(branch).estimatedReadingMinutes;
      }

      expect(minutesForChars(0), 0);
      expect(minutesForChars(1), 1);
      expect(minutesForChars(449), 1);
      expect(minutesForChars(450), 1);
      expect(minutesForChars(451), 2);
      expect(minutesForChars(900), 2);
      expect(minutesForChars(901), 3);

      // Single turn with whitespace-only narrative: turnCount > 0, totalChars == 0
      final blankTurnBranch = _buildBranch(
        turns: [_buildTurn(narrative: '  \n\t ')],
      );
      expect(
        StoryExporter.formatMetricsBadge(blankTurnBranch),
        '1 幕 · 0 字 · 约 0 分钟',
      );
    });

    test('falls back to latest non-null StoryState and deduplicates characters', () {
      final noStateBranch = _buildBranch(
        turns: [_buildTurn(narrative: '无状态幕')],
      );
      expect(
        StoryExporter.computeBranchMetrics(noStateBranch).characterCount,
        0,
      );

      final fallbackStateBranch = _buildBranch(
        turns: [
          _buildTurn(
            narrative: '第一幕',
            storyState: const StoryState(
              protagonistStatus: '初入宗门',
              characters: [
                CharacterStatus(name: '苏清婉', attitude: '冷淡'),
                CharacterStatus(name: ' 苏清婉 ', attitude: '警惕'),
                CharacterStatus(name: '林尘', attitude: '冷静'),
                CharacterStatus(name: '   ', attitude: '无效空名'),
                CharacterStatus(name: '', attitude: '空名'),
              ],
            ),
          ),
          _buildTurn(
            narrative: '第二幕暂无状态更新',
            storyState: null,
          ),
        ],
      );

      expect(
        StoryExporter.computeBranchMetrics(fallbackStateBranch).characterCount,
        2,
      );
    });

    test('counts only non-empty choices across all turns', () {
      final branch = _buildBranch(
        turns: [
          _buildTurn(
            narrative: '第一幕',
            choices: const ['选项一', '', '   ', '\t\n', '选项二'],
          ),
          _buildTurn(
            narrative: '第二幕',
            choices: const ['  选项三  '],
          ),
          _buildTurn(
            narrative: '第三幕',
            choices: const [],
          ),
        ],
      );

      final metrics = StoryExporter.computeBranchMetrics(branch);
      expect(metrics.choiceCount, 3);
    });

    test('supports value equality, hashCode, and toString on BranchExportMetrics', () {
      const a = BranchExportMetrics(
        turnCount: 3,
        totalChars: 901,
        estimatedReadingMinutes: 3,
        characterCount: 4,
        choiceCount: 6,
      );
      const b = BranchExportMetrics(
        turnCount: 3,
        totalChars: 901,
        estimatedReadingMinutes: 3,
        characterCount: 4,
        choiceCount: 6,
      );
      const c = BranchExportMetrics(
        turnCount: 3,
        totalChars: 900,
        estimatedReadingMinutes: 2,
        characterCount: 4,
        choiceCount: 6,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('turnCount: 3'));
      expect(a.toString(), contains('totalChars: 901'));
    });
  });
}
