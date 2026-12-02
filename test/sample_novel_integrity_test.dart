import 'package:flutter_test/flutter_test.dart';
import 'package:storyfork/models/story_models.dart';
import 'package:storyfork/services/chapter_parser.dart';
import 'package:storyfork/services/sample_novel.dart';
import 'package:storyfork/services/story_exporter.dart';

void main() {
  group('SampleNovelFactory integrity', () {
    const expectedChineseOrdinals = ['一', '二', '三', '四', '五', '六', '七', '八', '九', '十'];

    test('createDefaultSample returns a complete sample novel with valid metadata and chapters', () {
      final sample = SampleNovelFactory.createDefaultSample();

      expect(sample.id.trim(), isNotEmpty);
      expect(sample.title.trim(), isNotEmpty);
      expect(sample.author.trim(), isNotEmpty);
      expect(sample.isSample, isTrue);
      expect(sample.currentChapterIndex, 0);
      expect(sample.addedAt.year, greaterThanOrEqualTo(2026));
      expect(sample.chapters, isNotEmpty);
      expect(sample.currentChapterIndex, lessThan(sample.chapters.length));

      final seenTitles = <String>{};
      for (var i = 0; i < sample.chapters.length; i++) {
        final chapter = sample.chapters[i];
        final title = chapter.title.trim();
        final content = chapter.content.trim();

        expect(title, isNotEmpty, reason: 'Chapter $i title must not be empty');
        expect(content, isNotEmpty, reason: 'Chapter $i content must not be empty');
        expect(
          content.length,
          greaterThanOrEqualTo(50),
          reason: 'Chapter $i should contain substantive story content',
        );
        expect(
          seenTitles.add(title),
          isTrue,
          reason: 'Chapter titles must be unique within the sample novel',
        );
        expect(
          title.startsWith('第${expectedChineseOrdinals[i]}章'),
          isTrue,
          reason: 'Chapter $i title "$title" should follow sequential Chinese chapter numbering',
        );
      }
    });

    test('createCuratedShowcase contains unique, well-formed sample novels', () {
      final defaultSample = SampleNovelFactory.createDefaultSample();
      final showcase = SampleNovelFactory.createCuratedShowcase();

      expect(showcase.length, greaterThanOrEqualTo(3));
      expect(showcase.first.id, defaultSample.id);
      expect(showcase.first.title, defaultSample.title);

      final seenIds = <String>{};
      final seenNovelTitles = <String>{};

      for (final novel in showcase) {
        expect(novel.id.trim(), isNotEmpty);
        expect(seenIds.add(novel.id), isTrue, reason: 'Duplicate sample novel id: ${novel.id}');
        expect(novel.title.trim(), isNotEmpty);
        expect(
          seenNovelTitles.add(novel.title),
          isTrue,
          reason: 'Duplicate sample novel title: ${novel.title}',
        );
        expect(novel.author.trim(), isNotEmpty);
        expect(novel.isSample, isTrue);
        expect(novel.chapters, isNotEmpty);
        expect(novel.currentChapterIndex, inInclusiveRange(0, novel.chapters.length - 1));

        for (var i = 0; i < novel.chapters.length; i++) {
          final chapter = novel.chapters[i];
          expect(chapter.title.trim(), isNotEmpty);
          expect(chapter.content.trim(), isNotEmpty);
          expect(
            chapter.title.startsWith('第${expectedChineseOrdinals[i]}章'),
            isTrue,
            reason: '${novel.id} chapter $i title should be sequentially numbered',
          );
          expect(
            ChapterParser.estimateReadingMinutes(chapter.content),
            greaterThanOrEqualTo(1),
          );
        }
      }
    });

    test('curated showcase survives Novel JSON list encode/decode round-trip without data loss', () {
      final showcase = SampleNovelFactory.createCuratedShowcase();
      final encoded = Novel.encodeList(showcase);
      final decoded = Novel.decodeList(encoded);

      expect(decoded.length, showcase.length);
      for (var i = 0; i < showcase.length; i++) {
        final original = showcase[i];
        final restored = decoded[i];

        expect(restored.id, original.id);
        expect(restored.title, original.title);
        expect(restored.author, original.author);
        expect(restored.isSample, original.isSample);
        expect(restored.currentChapterIndex, original.currentChapterIndex);
        expect(restored.addedAt, original.addedAt);
        expect(restored.chapters.length, original.chapters.length);

        for (var j = 0; j < original.chapters.length; j++) {
          expect(restored.chapters[j].title, original.chapters[j].title);
          expect(restored.chapters[j].content, original.chapters[j].content);
        }
      }
    });
  });

  group('SampleNovelFactory integration with ChapterParser & StoryExporter', () {
    test('ChapterParser.parse round-trips serialized sample novel chapters accurately', () {
      final showcase = SampleNovelFactory.createCuratedShowcase();

      for (final novel in showcase) {
        final rawText = novel.chapters
            .map((c) => '${c.title}\n${c.content}')
            .join('\n\n');
        final parsed = ChapterParser.parse(rawText);

        expect(
          parsed.length,
          novel.chapters.length,
          reason: 'ChapterParser should recognize all chapters of ${novel.id}',
        );
        for (var i = 0; i < novel.chapters.length; i++) {
          expect(parsed[i].title, novel.chapters[i].title);
          expect(parsed[i].content, novel.chapters[i].content);
        }
      }
    });

    test('ChapterParser.buildContextExcerpt combines previous and current chapter for sample novel', () {
      final sample = SampleNovelFactory.createDefaultSample();
      final excerpt = ChapterParser.buildContextExcerpt(sample, 1, maxChars: 3000);

      expect(excerpt, contains('【上一章尾声：${sample.chapters[0].title}】'));
      expect(excerpt, contains('【当前章节：${sample.chapters[1].title}】'));
      expect(excerpt, contains(sample.chapters[1].content.trim()));
      expect(excerpt.length, lessThanOrEqualTo(3000));
    });

    test('StoryExporter formats a ForkBranch derived from default sample novel', () {
      final sample = SampleNovelFactory.createDefaultSample();
      final firstChapter = sample.chapters.first;
      final excerpt = ChapterParser.buildContextExcerpt(sample, 0, maxChars: 600);

      final branch = ForkBranch(
        id: 'branch_sample_001',
        novelId: sample.id,
        chapterIndex: 0,
        chapterTitle: firstChapter.title,
        title: '当场揭穿养魂佩',
        originalExcerpt: excerpt,
        turns: [
          ForkTurn(
            userAction: '当众点破苏清婉腰间养魂佩正在窃取灵根气运',
            narrative: '林尘没有去捡地上的退婚书，反而抬眼直视高台之下的苏清婉，袖中残玉微鸣。',
            choices: const ['逼问内门执事', '暂且隐忍离场'],
            storyState: const StoryState(
              protagonistStatus: '残玉苏醒，气运初返',
              location: '青云宗外门演武场',
              assets: ['暗绿残玉'],
              characters: [
                CharacterStatus(name: '苏清婉', attitude: '震惊戒备', affinity: -30, delta: -20),
              ],
            ),
            createdAt: DateTime(2026, 11, 30, 1, 0),
          ),
        ],
        updatedAt: DateTime(2026, 11, 30, 1, 5),
      );

      final markdown = StoryExporter.exportToMarkdown(
        branch: branch,
        novelTitle: sample.title,
        novelAuthor: sample.author,
        originalChapter: firstChapter,
        includeOriginalChapter: true,
        includeChoices: true,
      );

      expect(markdown, contains('# 《${sample.title}》平行世界改写'));
      expect(markdown, contains('- **原著作者**：${sample.author}'));
      expect(markdown, contains('- **原著分叉章节**：${firstChapter.title}'));
      expect(markdown, contains('## 原著章节原文：${firstChapter.title}'));
      expect(markdown, contains('林尘没有去捡地上的退婚书'));
      expect(markdown, contains('- 选项 1：逼问内门执事'));

      final metrics = StoryExporter.computeBranchMetrics(branch);
      expect(metrics.turnCount, 1);
      expect(metrics.totalChars, greaterThan(0));
      expect(metrics.characterCount, 1);
      expect(metrics.choiceCount, 2);

      final suggestedName = StoryExporter.suggestedFileName(
        branch: branch,
        format: ExportFormat.markdown,
        novelTitle: sample.title,
      );
      expect(suggestedName, endsWith('.md'));
      expect(suggestedName, isNot(contains('/')));
      expect(suggestedName, isNot(contains(':')));
    });
  });
}
