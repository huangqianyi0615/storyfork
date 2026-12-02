import 'package:material_ui/material_ui.dart';
import '../../models/story_models.dart';

enum PaperThemeMode {
  ricePaper(
    '宣纸白',
    Color(0xFFF7F4EE),
    Color(0xFF1C1916),
    Color(0xFF665E54),
    Color(0xFFC25127),
    Color(0xFFFFFFFF),
  ),
  parchment(
    '羊皮卷',
    Color(0xFFF1E7D2),
    Color(0xFF281F17),
    Color(0xFF6F5E4C),
    Color(0xFFA84824),
    Color(0xFFFAF2E1),
  ),
  inkNight(
    '墨玉黑',
    Color(0xFF121316),
    Color(0xFFECE6DC),
    Color(0xFF9B948A),
    Color(0xFFE68A52),
    Color(0xFF1B1E24),
  );

  final String label;
  final Color paperBg;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color accent;
  final Color cardBg;

  const PaperThemeMode(
    this.label,
    this.paperBg,
    this.inkPrimary,
    this.inkSecondary,
    this.accent,
    this.cardBg,
  );

  bool get isDark => this == PaperThemeMode.inkNight;

  String get shortLabel => switch (this) {
        PaperThemeMode.ricePaper => '宣纸',
        PaperThemeMode.parchment => '羊皮',
        PaperThemeMode.inkNight => '墨玉',
      };

  Color get elevatedSurface => switch (this) {
        PaperThemeMode.ricePaper => const Color(0xFFEDE8DF),
        PaperThemeMode.parchment => const Color(0xFFE5D8BC),
        PaperThemeMode.inkNight => const Color(0xFF242830),
      };

  Color get hairline => isDark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.09)
      : const Color(0xFF1C1916).withValues(alpha: 0.08);

  static PaperThemeMode fromName(String? name) {
    for (final m in PaperThemeMode.values) {
      if (m.name == name) return m;
    }
    return PaperThemeMode.ricePaper;
  }
}

class BookCoverPalette {
  final Color top;
  final Color bottom;
  final Color gold;
  final String genreTag;

  const BookCoverPalette(this.top, this.bottom, this.gold, this.genreTag);

  static const List<BookCoverPalette> presets = [
    BookCoverPalette(Color(0xFF18313E), Color(0xFF0B1820), Color(0xFFEAC88B), '仙侠逆命'),
    BookCoverPalette(Color(0xFF3E2418), Color(0xFF1A100B), Color(0xFFF0CB85), '盛唐诡案'),
    BookCoverPalette(Color(0xFF1A243A), Color(0xFF0D1220), Color(0xFFE8B97A), '深空硬科幻'),
    BookCoverPalette(Color(0xFF3F3527), Color(0xFF211B13), Color(0xFFE8CFA0), '私藏书卷'),
  ];

  static BookCoverPalette forId(String id) {
    if (id == 'sample_storyfork_001') return presets[0];
    if (id == 'sample_storyfork_002') return presets[1];
    if (id == 'sample_storyfork_003') return presets[2];
    final hash = id.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return presets[hash % presets.length];
  }
}

class BookCoverArt {
  static const List<String> _fallbackCovers = [
    'assets/covers/classic_vault.jpg',
    'assets/covers/jade_sect.jpg',
    'assets/covers/changan_rain.jpg',
    'assets/covers/starship_ark.jpg',
  ];

  static String assetForNovel(Novel novel) {
    switch (novel.id) {
      case 'sample_storyfork_001':
        return 'assets/covers/jade_sect.jpg';
      case 'sample_storyfork_002':
        return 'assets/covers/changan_rain.jpg';
      case 'sample_storyfork_003':
        return 'assets/covers/starship_ark.jpg';
      default:
        final hash = novel.id.codeUnits.fold<int>(0, (acc, c) => acc + c);
        return _fallbackCovers[hash % _fallbackCovers.length];
    }
  }

  static String pitchForNovel(Novel novel) {
    switch (novel.id) {
      case 'sample_storyfork_001':
        return '袖中暗绿残玉骤然滚烫——演武场水洼里的烫金退婚书，你签还是当众撕碎？';
      case 'sample_storyfork_002':
        return '坊门落锁、雨夜宵禁，青铜浑天仪停摆的一瞬，执伞真凶就在三步之内。';
      case 'sample_storyfork_003':
        return '距地球四百光年的方舟植物舱里，唯独你的第七号冬眠舱提前三百年亮起警报。';
      default:
        return novel.chapters.isNotEmpty
            ? '共收录 ${novel.chapters.length} 章原著文本，随时点击穿书开启平行时间线。'
            : '本地私藏书卷，读到意难平处随时介入改写结局。';
    }
  }
}

/// Editorial serif + tabular numeral typography helpers.
class StoryTypography {
  static const List<String> editorialSerifFallback = [
    'Songti SC',
    'STSong',
    'Noto Serif CJK SC',
    'Noto Serif SC',
    'SimSun',
    'Georgia',
    'serif',
  ];

  static TextStyle serifTitle({
    required double size,
    required Color color,
    FontWeight weight = FontWeight.w700,
    double height = 1.28,
    double letterSpacing = -0.2,
  }) {
    return TextStyle(
      fontFamilyFallback: editorialSerifFallback,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
      fontFeatures: const [FontFeature.enable('kern')],
    );
  }

  static TextStyle readingBody({
    required double size,
    required Color color,
    required bool useSerif,
    double height = 1.9,
  }) {
    return TextStyle(
      fontFamilyFallback: useSerif ? editorialSerifFallback : null,
      fontSize: size,
      height: height,
      letterSpacing: useSerif ? 0.35 : 0.25,
      color: color,
      fontFeatures: const [FontFeature.enable('kern')],
    );
  }

  static TextStyle numericLabel({
    required double size,
    required Color color,
    FontWeight weight = FontWeight.w600,
  }) {
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}

class StoryForkTheme {
  static ThemeData build(PaperThemeMode mode) {
    final brightness = mode.isDark ? Brightness.dark : Brightness.light;
    final cs = ColorScheme.fromSeed(
      seedColor: mode.accent,
      brightness: brightness,
      surface: mode.paperBg,
    ).copyWith(
      primary: mode.accent,
      surface: mode.paperBg,
      onSurface: mode.inkPrimary,
      onSurfaceVariant: mode.inkSecondary,
      surfaceContainerHighest: mode.cardBg,
    );

    return ThemeData(
      useMaterial3: true,
      // Eliminate harsh Android ink-ripple across iOS/mobile cards
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      brightness: brightness,
      colorScheme: cs,
      scaffoldBackgroundColor: mode.paperBg,
      appBarTheme: AppBarTheme(
        backgroundColor: mode.paperBg,
        foregroundColor: mode.inkPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dividerColor: mode.hairline,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: mode.isDark ? const Color(0xFF272B33) : const Color(0xFF221E1A),
        contentTextStyle: const TextStyle(
          color: Color(0xFFF7F4EE),
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
