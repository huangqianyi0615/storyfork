import 'package:material_ui/material_ui.dart';
import 'core/state/app_controller.dart';
import 'core/theme/storyfork_theme.dart';
import 'features/bookshelf/bookshelf_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StoryForkApp());
}

class StoryForkApp extends StatefulWidget {
  final AppController? controller;
  const StoryForkApp({super.key, this.controller});

  @override
  State<StoryForkApp> createState() => _StoryForkAppState();
}

class _StoryForkAppState extends State<StoryForkApp> {
  late final AppController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
    _controller.init();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'StoryFork',
          debugShowCheckedModeBanner: false,
          theme: StoryForkTheme.build(_controller.paperTheme),
          home: !_controller.loaded
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : BookshelfScreen(controller: _controller),
        );
      },
    );
  }
}
