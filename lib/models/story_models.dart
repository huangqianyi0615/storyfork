import 'dart:convert';

String _readString(dynamic value, [String fallback = '']) =>
    value is String ? value : fallback;

String? _readNonEmptyString(dynamic value) =>
    value is String && value.trim().isNotEmpty ? value : null;

bool _readBool(dynamic value, [bool fallback = false]) =>
    value is bool ? value : fallback;

int _readFiniteInt(dynamic value, {int fallback = 0}) =>
    value is num && value.isFinite ? value.toInt() : fallback;

int _readNonNegInt(dynamic value, {int fallback = 0}) {
  if (value is num && value.isFinite) {
    final v = value.toInt();
    return v < 0 ? 0 : v;
  }
  return fallback;
}

int? _readNullableNonNegInt(dynamic value) {
  if (value is num && value.isFinite) {
    final v = value.toInt();
    return v < 0 ? 0 : v;
  }
  return null;
}

DateTime _readDateTime(dynamic value) =>
    value is String ? (DateTime.tryParse(value) ?? DateTime.now()) : DateTime.now();

class ApiConfig {
  final String baseUrl;
  final String apiKey;
  final String model;
  final String readerPersona;

  const ApiConfig({
    this.baseUrl = 'https://api.deepseek.com/v1',
    this.apiKey = '',
    this.model = 'deepseek-chat',
    this.readerPersona = '穿越而来的神秘旁观者，知晓原著走向，性格果断',
  });

  bool get isConfigured =>
      baseUrl.trim().isNotEmpty && apiKey.trim().isNotEmpty && model.trim().isNotEmpty;

  ApiConfig copyWith({
    String? baseUrl,
    String? apiKey,
    String? model,
    String? readerPersona,
  }) {
    return ApiConfig(
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      readerPersona: readerPersona ?? this.readerPersona,
    );
  }

  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        'readerPersona': readerPersona,
      };

  factory ApiConfig.fromJson(Map<String, dynamic> json) => ApiConfig(
        baseUrl: _readString(json['baseUrl'], 'https://api.deepseek.com/v1'),
        apiKey: _readString(json['apiKey']),
        model: _readString(json['model'], 'deepseek-chat'),
        readerPersona: _readString(
          json['readerPersona'],
          '穿越而来的神秘旁观者，知晓原著走向，性格果断',
        ),
      );
}

class Chapter {
  final String title;
  final String content;

  const Chapter({required this.title, required this.content});

  Map<String, dynamic> toJson() => {'title': title, 'content': content};

  factory Chapter.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawContent = json['content'];
    if ((rawTitle != null && rawTitle is! String) ||
        (rawContent != null && rawContent is! String)) {
      throw const FormatException('Invalid Chapter field');
    }
    return Chapter(
      title: (rawTitle as String?) ?? '未命名章节',
      content: (rawContent as String?) ?? '',
    );
  }
}

class CharacterStatus {
  final String name;
  final String attitude;
  final int affinity;
  final int delta;

  const CharacterStatus({
    required this.name,
    required this.attitude,
    this.affinity = 0,
    this.delta = 0,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'attitude': attitude,
        'affinity': affinity,
        'delta': delta,
      };

  factory CharacterStatus.fromJson(Map<String, dynamic> json) => CharacterStatus(
        name: _readString(json['name'], '未知人物'),
        attitude: _readString(json['attitude'], '观望'),
        affinity: _readFiniteInt(json['affinity']),
        delta: _readFiniteInt(json['delta']),
      );
}

class StoryState {
  final String protagonistStatus;
  final String location;
  final List<String> assets;
  final List<CharacterStatus> characters;

  const StoryState({
    required this.protagonistStatus,
    this.location = '',
    this.assets = const [],
    this.characters = const [],
  });

  Map<String, dynamic> toJson() => {
        'protagonistStatus': protagonistStatus,
        'location': location,
        'assets': assets,
        'characters': characters.map((c) => c.toJson()).toList(),
      };

  factory StoryState.fromJson(Map<String, dynamic> json) {
    final protagonistStatus = json['protagonistStatus'] is String
        ? json['protagonistStatus'] as String
        : _readString(json['status'], '局势初变');
    final rawAssets = json['assets'];
    final assets = rawAssets is List
        ? rawAssets.map((e) => e.toString()).toList()
        : const <String>[];
    final rawCharacters = json['characters'];
    final characters = <CharacterStatus>[];
    if (rawCharacters is List) {
      for (final item in rawCharacters.whereType<Map>()) {
        try {
          characters.add(
            CharacterStatus.fromJson(Map<String, dynamic>.from(item)),
          );
        } catch (_) {
          // Skip malformed character entry
        }
      }
    }
    return StoryState(
      protagonistStatus: protagonistStatus,
      location: _readString(json['location']),
      assets: assets,
      characters: characters,
    );
  }
}

class ForkTurn {
  final String userAction;
  final String narrative;
  final List<String> choices;
  final StoryState? storyState;
  final DateTime createdAt;

  const ForkTurn({
    required this.userAction,
    required this.narrative,
    required this.choices,
    this.storyState,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'userAction': userAction,
        'narrative': narrative,
        'choices': choices,
        if (storyState != null) 'storyState': storyState!.toJson(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory ForkTurn.fromJson(Map<String, dynamic> json) {
    final rawUserAction = json['userAction'];
    final rawNarrative = json['narrative'];
    if ((rawUserAction != null && rawUserAction is! String) ||
        (rawNarrative != null && rawNarrative is! String)) {
      throw const FormatException('Invalid ForkTurn text field');
    }
    final rawChoices = json['choices'];
    final choices = rawChoices is List
        ? rawChoices.map((e) => e.toString()).toList()
        : const <String>[];
    StoryState? storyState;
    final rawStoryState = json['storyState'];
    if (rawStoryState is Map) {
      try {
        storyState = StoryState.fromJson(Map<String, dynamic>.from(rawStoryState));
      } catch (_) {
        storyState = null;
      }
    }
    return ForkTurn(
      userAction: (rawUserAction as String?) ?? '',
      narrative: (rawNarrative as String?) ?? '',
      choices: choices,
      storyState: storyState,
      createdAt: _readDateTime(json['createdAt']),
    );
  }
}

class ForkBranch {
  final String id;
  final String novelId;
  final int chapterIndex;
  final String chapterTitle;
  final String title;
  final String originalExcerpt;
  final List<ForkTurn> turns;
  final DateTime updatedAt;
  final String? parentBranchId;
  final int? parentTurnIndex;

  const ForkBranch({
    required this.id,
    required this.novelId,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.title,
    required this.originalExcerpt,
    required this.turns,
    required this.updatedAt,
    this.parentBranchId,
    this.parentTurnIndex,
  });

  bool get isRootBranch => parentBranchId == null;

  StoryState? get latestState {
    for (var i = turns.length - 1; i >= 0; i--) {
      if (turns[i].storyState != null) return turns[i].storyState;
    }
    return null;
  }

  ForkBranch copyWith({
    String? title,
    List<ForkTurn>? turns,
    DateTime? updatedAt,
    String? parentBranchId,
    int? parentTurnIndex,
    bool clearParent = false,
  }) {
    return ForkBranch(
      id: id,
      novelId: novelId,
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      title: title ?? this.title,
      originalExcerpt: originalExcerpt,
      turns: turns ?? this.turns,
      updatedAt: updatedAt ?? this.updatedAt,
      parentBranchId: clearParent ? null : (parentBranchId ?? this.parentBranchId),
      parentTurnIndex: clearParent ? null : (parentTurnIndex ?? this.parentTurnIndex),
    );
  }

  ForkBranch forkFromTurn(
    int turnIndex, {
    required String newId,
    String? customTitle,
  }) {
    final now = DateTime.now();
    final trimmedCustom = customTitle?.trim();

    if (turns.isEmpty) {
      return ForkBranch(
        id: newId,
        novelId: novelId,
        chapterIndex: chapterIndex,
        chapterTitle: chapterTitle,
        title: (trimmedCustom != null && trimmedCustom.isNotEmpty)
            ? trimmedCustom
            : '$title · 新世界',
        originalExcerpt: originalExcerpt,
        turns: const [],
        updatedAt: now,
        parentBranchId: id,
        parentTurnIndex: turnIndex < 0 ? 0 : turnIndex,
      );
    }

    final safeIndex = turnIndex.clamp(0, turns.length - 1);
    final copiedTurns = List<ForkTurn>.of(turns.sublist(0, safeIndex + 1));
    final fallbackTitle = _buildForkTitle(safeIndex, copiedTurns.last.userAction);

    return ForkBranch(
      id: newId,
      novelId: novelId,
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      title: (trimmedCustom != null && trimmedCustom.isNotEmpty)
          ? trimmedCustom
          : fallbackTitle,
      originalExcerpt: originalExcerpt,
      turns: copiedTurns,
      updatedAt: now,
      parentBranchId: id,
      parentTurnIndex: safeIndex,
    );
  }

  static String _buildForkTitle(int turnIndex, String userAction) {
    final cleaned = userAction.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) {
      return '第 ${turnIndex + 1} 幕裂变线';
    }
    final runes = cleaned.runes.toList(growable: false);
    final snippet = runes.length <= 10
        ? cleaned
        : '${String.fromCharCodes(runes.take(10))}…';
    return '第 ${turnIndex + 1} 幕 · $snippet';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'novelId': novelId,
        'chapterIndex': chapterIndex,
        'chapterTitle': chapterTitle,
        'title': title,
        'originalExcerpt': originalExcerpt,
        'turns': turns.map((t) => t.toJson()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
        if (parentBranchId != null) 'parentBranchId': parentBranchId,
        if (parentTurnIndex != null) 'parentTurnIndex': parentTurnIndex,
      };

  factory ForkBranch.fromJson(Map<String, dynamic> json) {
    final id = _readNonEmptyString(json['id']);
    final novelId = _readNonEmptyString(json['novelId']);
    if (id == null || novelId == null) {
      throw const FormatException('Missing ForkBranch identity');
    }
    final rawTurns = json['turns'];
    final turns = <ForkTurn>[];
    if (rawTurns is List) {
      for (final item in rawTurns.whereType<Map>()) {
        try {
          turns.add(ForkTurn.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {
          // Skip malformed turn entry
        }
      }
    }
    return ForkBranch(
      id: id,
      novelId: novelId,
      chapterIndex: _readNonNegInt(json['chapterIndex']),
      chapterTitle: _readString(json['chapterTitle']),
      title: _readString(json['title'], '平行世界分支'),
      originalExcerpt: _readString(json['originalExcerpt']),
      turns: turns,
      updatedAt: _readDateTime(json['updatedAt']),
      parentBranchId: _readNonEmptyString(json['parentBranchId']),
      parentTurnIndex: _readNullableNonNegInt(json['parentTurnIndex']),
    );
  }
}

class Novel {
  final String id;
  final String title;
  final String author;
  final List<Chapter> chapters;
  final int currentChapterIndex;
  final bool isSample;
  final DateTime addedAt;

  const Novel({
    required this.id,
    required this.title,
    required this.author,
    required this.chapters,
    this.currentChapterIndex = 0,
    this.isSample = false,
    required this.addedAt,
  });

  Novel copyWith({int? currentChapterIndex}) {
    return Novel(
      id: id,
      title: title,
      author: author,
      chapters: chapters,
      currentChapterIndex: currentChapterIndex ?? this.currentChapterIndex,
      isSample: isSample,
      addedAt: addedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'chapters': chapters.map((c) => c.toJson()).toList(),
        'currentChapterIndex': currentChapterIndex,
        'isSample': isSample,
        'addedAt': addedAt.toIso8601String(),
      };

  factory Novel.fromJson(Map<String, dynamic> json) {
    final id = _readNonEmptyString(json['id']);
    if (id == null) {
      throw const FormatException('Missing Novel id');
    }
    final rawChapters = json['chapters'];
    final chapters = <Chapter>[];
    if (rawChapters is List) {
      for (final item in rawChapters.whereType<Map>()) {
        try {
          chapters.add(Chapter.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {
          // Skip malformed chapter entry
        }
      }
    }
    return Novel(
      id: id,
      title: _readString(json['title'], '未命名小说'),
      author: _readString(json['author'], '本地导入'),
      chapters: chapters,
      currentChapterIndex: _readNonNegInt(json['currentChapterIndex']),
      isSample: _readBool(json['isSample']),
      addedAt: _readDateTime(json['addedAt']),
    );
  }

  static String encodeList(List<Novel> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<Novel> decodeList(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Novels root must be a JSON list');
    }
    final novels = <Novel>[];
    for (final item in decoded.whereType<Map>()) {
      try {
        novels.add(Novel.fromJson(Map<String, dynamic>.from(item)));
      } catch (_) {
        // Skip malformed novel entry
      }
    }
    return novels;
  }
}
