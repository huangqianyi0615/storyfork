import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyfork/core/state/app_controller.dart';
import 'package:storyfork/core/theme/storyfork_theme.dart';
import 'package:storyfork/features/bookshelf/bookshelf_screen.dart';

/// Loads a real macOS CJK font + Flutter MaterialIcons into the headless test
/// engine so Chinese glyphs and icons render crisply instead of Ahem black boxes.
Future<String?> _loadRealAuditFonts() async {
  const cjkFamily = 'StoryForkAuditCJK';
  const cjkCandidates = [
    '/System/Library/Fonts/Hiragino Sans GB.ttc',
    '/System/Library/Fonts/STHeiti Medium.ttc',
    '/System/Library/Fonts/PingFang.ttc',
  ];
  String? loadedFamily;
  for (final fontPath in cjkCandidates) {
    final f = File(fontPath);
    if (f.existsSync()) {
      final bytes = await f.readAsBytes();
      final loader = FontLoader(cjkFamily)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      loadedFamily = cjkFamily;
      break;
    }
  }

  // Also load MaterialIcons from the active Flutter SDK cache if present
  final flutterRootCandidates = [
    Platform.environment['FLUTTER_ROOT'],
    '/opt/homebrew/share/flutter',
  ];
  for (final root in flutterRootCandidates) {
    if (root == null || root.isEmpty) continue;
    final iconFont = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (iconFont.existsSync()) {
      final bytes = await iconFont.readAsBytes();
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      break;
    }
  }
  return loadedFamily;
}

void main() {
  testWidgets(
    'Headless 390x844@2x visual audit frame renders cleanly with real CJK font',
    (WidgetTester tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});

      final cjkFamily = await tester.runAsync(_loadRealAuditFonts);

      // Narrow iPhone 390x844 logical viewport at 2x scale (780x1688 PNG)
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = const Size(390 * 2.0, 844 * 2.0);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final errors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        errors.add(details);
      };
      addTearDown(() {
        FlutterError.onError = oldOnError;
      });

      final controller = AppController();
      await tester.runAsync(() => controller.init());
      addTearDown(controller.dispose);

      final baseTheme = StoryForkTheme.build(PaperThemeMode.ricePaper);
      final auditTheme = cjkFamily == null
          ? baseTheme
          : baseTheme.copyWith(
              textTheme: baseTheme.textTheme.apply(fontFamily: cjkFamily),
              primaryTextTheme:
                  baseTheme.primaryTextTheme.apply(fontFamily: cjkFamily),
            );

      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: auditTheme,
            home: BookshelfScreen(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(seconds: 2));

      // Zero layout overflow or runtime widget exceptions permitted
      expect(
        errors,
        isEmpty,
        reason: errors.map((e) => e.exceptionAsString()).join('\n'),
      );

      // Capture PNG directly into gitignored build/visual-audit/
      final outPath = 'build/visual-audit/bookshelf_390x844.png';
      final byteLen = await tester.runAsync<int>(() async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final bytes = byteData!.buffer.asUint8List();
        final outFile = File(outPath);
        outFile.parent.createSync(recursive: true);
        outFile.writeAsBytesSync(bytes);
        return bytes.length;
      });

      expect(byteLen, isNotNull);
      expect(byteLen!, greaterThan(8000));
    },
  );
}
