import 'package:flutter/foundation.dart';
import '../../models/story_models.dart';
import '../../services/storage_service.dart';
import '../theme/storyfork_theme.dart';

class AppController extends ChangeNotifier {
  final StorageService _storage;

  AppController({StorageService? storage}) : _storage = storage ?? StorageService();

  bool _loaded = false;
  PaperThemeMode _paperTheme = PaperThemeMode.ricePaper;
  double _fontSize = 18.0;
  List<Novel> _novels = const [];
  List<ForkBranch> _branches = const [];
  ApiConfig _apiConfig = const ApiConfig();
  int _forkSequence = 0;

  bool get loaded => _loaded;
  PaperThemeMode get paperTheme => _paperTheme;
  double get fontSize => _fontSize;
  List<Novel> get novels => List.unmodifiable(_novels);
  List<ForkBranch> get branches => List.unmodifiable(_branches);
  ApiConfig get apiConfig => _apiConfig;

  List<ForkBranch> branchesForNovel(String novelId) =>
      _branches.where((b) => b.novelId == novelId).toList();

  Future<void> init() async {
    final results = await Future.wait<Object>([
      _storage.loadNovels(),
      _storage.loadBranches(),
      _storage.loadApiConfig(),
      _storage.loadPaperTheme(),
      _storage.loadFontSize(),
    ]);
    _novels = results[0] as List<Novel>;
    _branches = results[1] as List<ForkBranch>;
    _apiConfig = results[2] as ApiConfig;
    _paperTheme = results[3] as PaperThemeMode;
    _fontSize = results[4] as double;
    _loaded = true;
    notifyListeners();
  }

  Future<void> addNovel(Novel novel) async {
    _novels = [novel, ..._novels];
    notifyListeners();
    await _storage.saveNovels(_novels);
  }

  Future<void> deleteNovel(String novelId) async {
    _novels = _novels.where((n) => n.id != novelId).toList();
    final remainingBranches = _branches.where((b) => b.novelId != novelId).toList();
    final removedBranches = remainingBranches.length != _branches.length;
    if (removedBranches) {
      _branches = remainingBranches;
    }
    notifyListeners();
    await _storage.saveNovels(_novels);
    if (removedBranches) {
      await _storage.saveBranches(_branches);
    }
  }

  Future<void> updateReadingProgress(String novelId, int chapterIndex) async {
    _novels = _novels.map((n) {
      if (n.id != novelId) return n;
      final clamped = n.chapters.isEmpty
          ? 0
          : chapterIndex.clamp(0, n.chapters.length - 1).toInt();
      return n.copyWith(currentChapterIndex: clamped);
    }).toList();
    notifyListeners();
    await _storage.saveNovels(_novels);
  }

  Future<void> saveBranch(ForkBranch branch) async {
    final next = List<ForkBranch>.from(_branches);
    final idx = next.indexWhere((b) => b.id == branch.id);
    if (idx >= 0) {
      next[idx] = branch;
    } else {
      next.insert(0, branch);
    }
    _branches = next;
    notifyListeners();
    await _storage.saveBranches(_branches);
  }

  Future<ForkBranch> forkBranchFromTurn(
    ForkBranch source,
    int turnIndex, {
    String? customTitle,
  }) async {
    final next = List<ForkBranch>.from(_branches);
    final sourceIdx = next.indexWhere((b) => b.id == source.id);
    if (sourceIdx < 0) {
      next.insert(0, source);
    } else {
      next[sourceIdx] = source;
    }

    _forkSequence += 1;
    final newId = 'branch_${DateTime.now().microsecondsSinceEpoch}_$_forkSequence';
    final child = source.forkFromTurn(
      turnIndex,
      newId: newId,
      customTitle: customTitle,
    );
    next.insert(0, child);

    _branches = next;
    notifyListeners();
    await _storage.saveBranches(_branches);
    return child;
  }

  Future<void> deleteBranch(String branchId) async {
    final targetIdx = _branches.indexWhere((b) => b.id == branchId);
    if (targetIdx < 0) return;

    final target = _branches[targetIdx];
    final next = <ForkBranch>[];
    for (final b in _branches) {
      if (b.id == branchId) continue;
      if (b.parentBranchId == branchId) {
        if (target.parentBranchId == null || target.parentBranchId == b.id) {
          next.add(b.copyWith(clearParent: true));
        } else {
          next.add(
            b.copyWith(
              parentBranchId: target.parentBranchId,
              parentTurnIndex: target.parentTurnIndex,
            ),
          );
        }
      } else {
        next.add(b);
      }
    }

    _branches = next;
    notifyListeners();
    await _storage.saveBranches(_branches);
  }

  Future<void> saveApiConfig(ApiConfig config) async {
    _apiConfig = config;
    notifyListeners();
    await _storage.saveApiConfig(config);
  }

  Future<void> setPaperTheme(PaperThemeMode mode) async {
    if (_paperTheme == mode) return;
    _paperTheme = mode;
    notifyListeners();
    await _storage.savePaperTheme(mode);
  }

  Future<void> cyclePaperTheme() async {
    final idx = (PaperThemeMode.values.indexOf(_paperTheme) + 1) % PaperThemeMode.values.length;
    await setPaperTheme(PaperThemeMode.values[idx]);
  }

  Future<void> setFontSize(double size) async {
    final clamped = size.clamp(14.0, 26.0);
    _fontSize = clamped;
    notifyListeners();
    await _storage.saveFontSize(clamped);
  }
}
