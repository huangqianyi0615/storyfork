import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme/storyfork_theme.dart';
import '../models/story_models.dart';
import 'sample_novel.dart';

class StorageService {
  static const _novelsKey = 'storyfork_novels_v1';
  static const _branchesKey = 'storyfork_branches_v1';
  static const _apiConfigKey = 'storyfork_api_config_v1';
  static const _paperThemeKey = 'storyfork_paper_theme_v2';
  static const _fontSizeKey = 'storyfork_font_size_v1';
  static const _showcaseSeededKey = 'storyfork_showcase_v2_seeded';

  Future<List<Novel>> loadNovels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_novelsKey);
      if (raw == null || raw.isEmpty) {
        final showcase = SampleNovelFactory.createCuratedShowcase();
        await saveNovels(showcase);
        await prefs.setBool(_showcaseSeededKey, true);
        return showcase;
      }
      final list = Novel.decodeList(raw);
      if (list.isEmpty) {
        return SampleNovelFactory.createCuratedShowcase();
      }
      // Seamlessly upgrade legacy 1-book shelf with the 2 new illustrated showcase editions
      var alreadySeeded = false;
      try {
        alreadySeeded = prefs.getBool(_showcaseSeededKey) ?? false;
      } catch (_) {
        alreadySeeded = false;
      }
      if (!alreadySeeded) {
        final existingIds = list.map((n) => n.id).toSet();
        final extras = SampleNovelFactory.createCuratedShowcase()
            .where((s) => !existingIds.contains(s.id))
            .toList();
        final merged = [
          ...list.map(
            (n) => n.id == 'sample_storyfork_001' &&
                    n.author == 'StoryFork 内置互动范本'
                ? Novel(
                    id: n.id,
                    title: n.title,
                    author: '白露洲 · 仙侠互动典藏',
                    chapters: n.chapters,
                    currentChapterIndex: n.currentChapterIndex,
                    isSample: n.isSample,
                    addedAt: n.addedAt,
                  )
                : n,
          ),
          ...extras,
        ];
        await saveNovels(merged);
        await prefs.setBool(_showcaseSeededKey, true);
        return merged;
      }
      return list;
    } catch (_) {
      return SampleNovelFactory.createCuratedShowcase();
    }
  }

  Future<void> saveNovels(List<Novel> novels) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_novelsKey, Novel.encodeList(novels));
  }

  Future<List<ForkBranch>> loadBranches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_branchesKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final branches = <ForkBranch>[];
      for (final item in decoded.whereType<Map>()) {
        try {
          branches.add(ForkBranch.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {
          // Skip malformed branch entry
        }
      }
      return branches;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveBranches(List<ForkBranch> branches) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _branchesKey,
      jsonEncode(branches.map((b) => b.toJson()).toList()),
    );
  }

  Future<ApiConfig> loadApiConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_apiConfigKey);
      if (raw == null || raw.isEmpty) return const ApiConfig();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const ApiConfig();
      return ApiConfig.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return const ApiConfig();
    }
  }

  Future<void> saveApiConfig(ApiConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiConfigKey, jsonEncode(config.toJson()));
  }

  Future<PaperThemeMode> loadPaperTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return PaperThemeMode.fromName(prefs.getString(_paperThemeKey));
    } catch (_) {
      return PaperThemeMode.ricePaper;
    }
  }

  Future<void> savePaperTheme(PaperThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_paperThemeKey, mode.name);
  }

  Future<double> loadFontSize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.get(_fontSizeKey);
      if (raw is num && raw.isFinite) {
        return raw.toDouble().clamp(14.0, 26.0);
      }
      return 18.0;
    } catch (_) {
      return 18.0;
    }
  }

  Future<void> saveFontSize(double size) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontSizeKey, size);
  }
}
