import 'package:material_ui/material_ui.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/storyfork_theme.dart';
import '../../models/story_models.dart';
import '../../services/ai_story_service.dart';

Future<void> showApiSettingsSheet(
  BuildContext context,
  AppController controller, {
  AiStoryService? aiService,
}) {
  final mode = controller.paperTheme;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: mode.paperBg,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      side: BorderSide(color: mode.hairline),
    ),
    builder: (ctx) => _ApiSettingsSheetBody(
      controller: controller,
      aiService: aiService,
    ),
  );
}

class _ApiSettingsSheetBody extends StatefulWidget {
  final AppController controller;
  final AiStoryService? aiService;

  const _ApiSettingsSheetBody({
    required this.controller,
    this.aiService,
  });

  @override
  State<_ApiSettingsSheetBody> createState() => _ApiSettingsSheetBodyState();
}

class _ApiSettingsSheetBodyState extends State<_ApiSettingsSheetBody> {
  static const List<({String label, String persona})> _personaPresets = [
    (
      label: '神秘旁观者',
      persona: '知晓部分原著走向的神秘局外人，表面冷静克制，总在关键节点暗中落子撬动局势。',
    ),
    (
      label: '腹黑谋士',
      persona: '深谙权谋与人心博弈的幕后棋手，善于借力打力、以退为进，不动声色掌控全局。',
    ),
    (
      label: '爽文破局者',
      persona: '杀伐果断、绝不吃亏的破局者，面对挑衅与阴谋直接掀桌反杀，一路逆袭改写命运。',
    ),
    (
      label: '毒舌乐子人',
      persona: '看热闹不嫌事大的毒舌吐槽役，总能用精准犀利的反问打破尴尬，顺手把反派气到破防。',
    ),
  ];

  late final AiStoryService _aiService = widget.aiService ?? AiStoryService();
  late final TextEditingController _baseUrlCtrl;
  late final TextEditingController _apiKeyCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _personaCtrl;

  bool _testing = false;
  bool _obscureKey = true;
  String? _testFeedback;
  bool _testSuccess = false;
  bool _clearedToDemoHint = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.apiConfig;
    _baseUrlCtrl = TextEditingController(text: cfg.baseUrl);
    _apiKeyCtrl = TextEditingController(text: cfg.apiKey);
    _modelCtrl = TextEditingController(text: cfg.model);
    _personaCtrl = TextEditingController(text: cfg.readerPersona);
    _apiKeyCtrl.addListener(_handleApiKeyChanged);
  }

  void _handleApiKeyChanged() {
    if (!mounted) return;
    setState(() {
      if (_apiKeyCtrl.text.trim().isNotEmpty && _clearedToDemoHint) {
        _clearedToDemoHint = false;
      }
    });
  }

  @override
  void dispose() {
    _apiKeyCtrl.removeListener(_handleApiKeyChanged);
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelCtrl.dispose();
    _personaCtrl.dispose();
    super.dispose();
  }

  ApiConfig _draftConfig() => ApiConfig(
        baseUrl: _baseUrlCtrl.text.trim(),
        apiKey: _apiKeyCtrl.text.trim(),
        model: _modelCtrl.text.trim(),
        readerPersona: _personaCtrl.text.trim(),
      );

  Future<void> _runTest() async {
    setState(() {
      _testing = true;
      _testFeedback = null;
      _clearedToDemoHint = false;
    });
    try {
      final msg = await _aiService.testConnection(_draftConfig());
      if (!mounted) return;
      setState(() {
        _testSuccess = true;
        _testFeedback = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testSuccess = false;
        _testFeedback = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  InputDecoration _fieldDecoration({
    required PaperThemeMode mode,
    required String label,
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: mode.inkSecondary),
      hintStyle: TextStyle(color: mode.inkSecondary.withValues(alpha: 0.72)),
      filled: true,
      fillColor: mode.cardBg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: mode.hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: mode.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: mode.accent, width: 1.4),
      ),
      isDense: true,
      suffixIcon: suffixIcon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.controller.paperTheme;
    final hasKey = _apiKeyCtrl.text.trim().isNotEmpty;
    final feedbackBg = _testSuccess
        ? (mode.isDark
            ? const Color(0xFF4CAF50).withValues(alpha: 0.16)
            : const Color(0xFF2E7D32).withValues(alpha: 0.10))
        : (mode.isDark
            ? const Color(0xFFEF5350).withValues(alpha: 0.16)
            : const Color(0xFFC62828).withValues(alpha: 0.10));
    final feedbackBorder = _testSuccess
        ? (mode.isDark
            ? const Color(0xFF81C784).withValues(alpha: 0.42)
            : const Color(0xFF2E7D32).withValues(alpha: 0.35))
        : (mode.isDark
            ? const Color(0xFFFF8A80).withValues(alpha: 0.42)
            : const Color(0xFFC62828).withValues(alpha: 0.35));
    final feedbackTextColor = _testSuccess
        ? (mode.isDark ? const Color(0xFF81C784) : const Color(0xFF1B5E20))
        : (mode.isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C));

    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        4,
        22,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '模型引擎配置 (BYOK)',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: mode.inkPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '密钥仅保存在本机，直连模型无中间商；留空 Key 自动开启免配置演示模式。',
              style: TextStyle(fontSize: 12.5, color: mode.inkSecondary),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _presetChip(
                  mode,
                  'DeepSeek',
                  'https://api.deepseek.com/v1',
                  'deepseek-chat',
                ),
                _presetChip(
                  mode,
                  'Gemini 3.8 Flash',
                  'https://generativelanguage.googleapis.com/v1beta/openai',
                  'gemini-3.8-flash',
                ),
                _presetChip(
                  mode,
                  'OpenAI',
                  'https://api.openai.com/v1',
                  'gpt-4.1-mini',
                ),
                _presetChip(
                  mode,
                  '本地 Ollama',
                  'http://127.0.0.1:11434/v1',
                  'qwen2.5:7b',
                  defaultKey: 'ollama',
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _baseUrlCtrl,
              style: TextStyle(color: mode.inkPrimary),
              decoration: _fieldDecoration(mode: mode, label: 'Base URL'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _apiKeyCtrl,
              obscureText: _obscureKey,
              style: TextStyle(color: mode.inkPrimary),
              decoration: _fieldDecoration(
                mode: mode,
                label: 'API Key',
                hint: 'sk-... 或 AIza...',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureKey ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    size: 18,
                    color: mode.inkSecondary,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
            ),
            if (hasKey) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () {
                    _apiKeyCtrl.clear();
                    setState(() {
                      _testFeedback = null;
                      _clearedToDemoHint = true;
                    });
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: mode.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.cleaning_services_outlined, size: 15),
                  label: const Text(
                    '清空 Key（切回演示模式）',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ] else if (_clearedToDemoHint) ...[
              const SizedBox(height: 6),
              Text(
                '已清空 API Key，点击「保存并启用」即可切回免配置演示模式。',
                style: TextStyle(fontSize: 12, color: mode.accent, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _modelCtrl,
              style: TextStyle(color: mode.inkPrimary),
              decoration: _fieldDecoration(mode: mode, label: '模型名称 (Model)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _personaCtrl,
              maxLines: 2,
              style: TextStyle(color: mode.inkPrimary),
              decoration: _fieldDecoration(
                mode: mode,
                label: '穿书人设（AI 将围绕此人设推演剧情）',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _personaPresets
                  .map(
                    (preset) => ActionChip(
                      label: Text(
                        preset.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: mode.inkPrimary,
                        ),
                      ),
                      backgroundColor: mode.cardBg,
                      side: BorderSide(color: mode.hairline),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      onPressed: () {
                        _personaCtrl.text = preset.persona;
                        _personaCtrl.selection = TextSelection.collapsed(
                          offset: preset.persona.length,
                        );
                        setState(() {});
                      },
                    ),
                  )
                  .toList(),
            ),
            if (_testFeedback != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: feedbackBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: feedbackBorder),
                ),
                child: Text(
                  _testFeedback!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: feedbackTextColor,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _testing ? null : _runTest,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: mode.inkPrimary,
                      side: BorderSide(color: mode.hairline),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: _testing
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: mode.accent,
                            ),
                          )
                        : const Icon(Icons.wifi_tethering_rounded, size: 18),
                    label: const Text('测试连接'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () async {
                      await widget.controller.saveApiConfig(_draftConfig());
                      if (!context.mounted) return;
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('模型配置已保存在本机')),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: mode.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('保存并启用', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _presetChip(
    PaperThemeMode mode,
    String label,
    String url,
    String model, {
    String? defaultKey,
  }) {
    return ActionChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: mode.inkPrimary,
        ),
      ),
      backgroundColor: mode.cardBg,
      side: BorderSide(color: mode.hairline),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onPressed: () {
        _baseUrlCtrl.text = url;
        _modelCtrl.text = model;
        if (defaultKey != null) {
          _apiKeyCtrl.text = defaultKey;
        } else if (_apiKeyCtrl.text.trim().toLowerCase() == 'ollama') {
          _apiKeyCtrl.clear();
        }
        setState(() {
          _testFeedback = null;
          _clearedToDemoHint = false;
        });
      },
    );
  }
}
