import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/story_models.dart';

class ParsedStoryResult {
  final String narrative;
  final StoryState? storyState;
  final List<String> choices;

  const ParsedStoryResult({
    required this.narrative,
    this.storyState,
    required this.choices,
  });
}

class AiStoryService {
  static const String stateDelimiter = '---STATE---';
  static const String choiceDelimiter = '---CHOICES---';
  static const Duration defaultStreamIdleTimeout = Duration(seconds: 45);
  static const Duration defaultDemoChunkDelay = Duration(milliseconds: 16);

  final http.Client Function() _clientFactory;
  final Duration streamIdleTimeout;
  final Duration demoChunkDelay;

  AiStoryService({
    http.Client Function()? clientFactory,
    this.streamIdleTimeout = defaultStreamIdleTimeout,
    this.demoChunkDelay = defaultDemoChunkDelay,
  }) : _clientFactory = clientFactory ?? http.Client.new;

  static String resolveChatEndpoint(String baseUrl) {
    final normalized = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return normalized.endsWith('/chat/completions')
        ? normalized
        : '$normalized/chat/completions';
  }

  static Uri _parseEndpointUri(String baseUrl) {
    final endpoint = resolveChatEndpoint(baseUrl);
    final uri = Uri.tryParse(endpoint);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw Exception('Base URL 格式无效，请填写以 http:// 或 https:// 开头的有效地址');
    }
    return uri;
  }

  Future<String> testConnection(ApiConfig config) async {
    if (!config.isConfigured) {
      throw Exception('请先填全 Base URL、API Key 和模型名称');
    }
    final uri = _parseEndpointUri(config.baseUrl);
    final client = _clientFactory();
    try {
      final resp = await client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${config.apiKey.trim()}',
            },
            body: jsonEncode({
              'model': config.model.trim(),
              'max_tokens': 12,
              'messages': const [
                {'role': 'user', 'content': '只回复两个字：连通'},
              ],
            }),
          )
          .timeout(const Duration(seconds: 20));

      final bodyText = utf8.decode(resp.bodyBytes, allowMalformed: true);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('HTTP ${resp.statusCode}: $bodyText');
      }

      final Object? decoded;
      try {
        decoded = jsonDecode(bodyText);
      } on FormatException {
        throw Exception('接口返回的不是合法 JSON 响应');
      }
      if (decoded is! Map<String, dynamic>) {
        throw Exception('接口返回的 JSON 结构异常（需要对象类型）');
      }

      final choices = decoded['choices'];
      String reply = 'OK';
      if (choices is List && choices.isNotEmpty) {
        final first = choices.first;
        if (first is Map) {
          final message = first['message'];
          if (message is Map && message['content'] is String) {
            final content = (message['content'] as String).trim();
            if (content.isNotEmpty) {
              reply = content;
            }
          }
        }
      }
      return '连接成功（${config.model} 回复：$reply）';
    } finally {
      client.close();
    }
  }

  static ParsedStoryResult parseResponse(String fullText) {
    final stateIdx = fullText.indexOf(stateDelimiter);
    final choiceIdx = fullText.indexOf(choiceDelimiter);

    // Determine end of clean narrative (earliest delimiter)
    int narrativeEnd = fullText.length;
    if (stateIdx != -1 && stateIdx < narrativeEnd) narrativeEnd = stateIdx;
    if (choiceIdx != -1 && choiceIdx < narrativeEnd) narrativeEnd = choiceIdx;
    final narrative = fullText.substring(0, narrativeEnd).trim();

    // Parse optional ---STATE--- JSON defensively (never crashes UI)
    StoryState? parsedState;
    if (stateIdx != -1) {
      final stateStart = stateIdx + stateDelimiter.length;
      final stateEnd = (choiceIdx != -1 && choiceIdx > stateStart) ? choiceIdx : fullText.length;
      final rawState = fullText
          .substring(stateStart, stateEnd)
          .trim()
          .replaceAll(RegExp(r'^```(?:json)?\s*|\s*```$'), '')
          .trim();
      parsedState = _tryParseStateJson(rawState);
    }

    // Parse ---CHOICES---
    List<String> choices = const [
      '顺势追问背后的隐情',
      '不动声色，暗中观察局势变化',
      '打破常规，直接采取强硬行动',
    ];
    if (choiceIdx != -1) {
      final choiceStart = choiceIdx + choiceDelimiter.length;
      final choiceEnd =
          (stateIdx != -1 && stateIdx > choiceStart) ? stateIdx : fullText.length;
      final choiceBlock = fullText.substring(choiceStart, choiceEnd).trim();
      final extracted = choiceBlock
          .split('\n')
          .map(
            (line) => line
                .trim()
                .replaceFirst(RegExp(r'^(?:[-*•]+|\d+[.、)）])\s*'), '')
                .trim(),
          )
          .where((line) => line.isNotEmpty)
          .take(3)
          .toList();
      if (extracted.isNotEmpty) {
        choices = extracted;
      }
    }

    return ParsedStoryResult(
      narrative: narrative,
      storyState: parsedState,
      choices: choices,
    );
  }

  static StoryState? _tryParseStateJson(String raw) {
    if (raw.isEmpty) return null;
    try {
      final firstBrace = raw.indexOf('{');
      final lastBrace = raw.lastIndexOf('}');
      if (firstBrace == -1 || lastBrace <= firstBrace) return null;
      final jsonStr = raw.substring(firstBrace, lastBrace + 1);
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      return StoryState.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  /// Hides both ---STATE--- and ---CHOICES--- metadata tails during live streaming.
  static String visibleNarrativeWhileStreaming(String accumulated) {
    int cut = accumulated.length;
    final stateIdx = accumulated.indexOf(stateDelimiter);
    final choiceIdx = accumulated.indexOf(choiceDelimiter);
    if (stateIdx != -1 && stateIdx < cut) cut = stateIdx;
    if (choiceIdx != -1 && choiceIdx < cut) cut = choiceIdx;
    if (cut < accumulated.length) {
      return accumulated.substring(0, cut).trimRight();
    }

    // Suppress only genuine trailing prefixes of ---STATE--- / ---CHOICES---
    final maxPrefixLen = choiceDelimiter.length - 1;
    final minStart = (accumulated.length - maxPrefixLen).clamp(0, accumulated.length);
    for (var start = minStart; start < accumulated.length; start++) {
      final tail = accumulated.substring(start);
      final isDelimiterPrefix =
          stateDelimiter.startsWith(tail) || choiceDelimiter.startsWith(tail);
      if (!isDelimiterPrefix) continue;

      if (tail.length <= 3 && start > 0 && accumulated[start - 1] != '\n') {
        continue;
      }
      return accumulated.substring(0, start).trimRight();
    }
    return accumulated;
  }

  Stream<String> streamNextTurn({
    required ApiConfig config,
    required ForkBranch branch,
    required String userAction,
  }) async* {
    if (!config.isConfigured) {
      yield* _demoStream(branch: branch, userAction: userAction);
      return;
    }

    final uri = _parseEndpointUri(config.baseUrl);
    final latestStateJson =
        branch.latestState != null ? jsonEncode(branch.latestState!.toJson()) : '无（首幕初始化）';

    final messages = <Map<String, String>>[
      {
        'role': 'system',
        'content': '''你是顶级中文互动小说共创引擎 StoryFork。
读者正在“穿书”介入一部小说的平行世界，你必须严格按以下三段格式输出：

【第一段：小说正文】
- 延续原著文风、人物性格与张力，写 280~450 字沉浸式小说正文，分段自然，绝不要用聊天机器人语气。
- 读者的行动必须真实改写剧情走向，制造爽感、反转与悬念。
- 读者人设：${config.readerPersona}
- 上一幕状态参考：$latestStateJson

【第二段：动态状态快照】
正文结束后另起一行输出 $stateDelimiter，紧跟一行合法单行 JSON（不要加 markdown 代码块）：
{"protagonistStatus":"主角当前境界/状态(8字内)","location":"当前场景(8字内)","assets":["关键筹码/法宝1","筹码2"],"characters":[{"name":"关键人物名","attitude":"当前态度(4字内)","affinity":数值(-100到100),"delta":本回合变化值}]}
（characters 最多列 3 个在场核心人物，delta 体现刚才行动带来的态度波动）

【第三段：命运分支选项】
另起一行输出 $choiceDelimiter，紧跟 3 个风格迥异的行动选项（每行 1 个，编号 1. 2. 3.，每个 12~26 字）：
1. 正面硬刚/高燃反击
2. 智取布局/借力打力
3. 出人意料的脑洞/骚操作

原著切入前上下文节选：
${branch.originalExcerpt}'''
      },
    ];

    for (final turn in branch.turns) {
      messages.add({'role': 'user', 'content': '【我的行动】${turn.userAction}'});
      messages.add({'role': 'assistant', 'content': turn.narrative});
    }
    messages.add({'role': 'user', 'content': '【我的行动】$userAction'});

    final client = _clientFactory();
    try {
      final req = http.Request('POST', uri)
        ..headers['Content-Type'] = 'application/json'
        ..headers['Authorization'] = 'Bearer ${config.apiKey.trim()}'
        ..body = jsonEncode({
          'model': config.model.trim(),
          'stream': true,
          'temperature': 0.85,
          'messages': messages,
        });

      final streamedResponse = await client.send(req).timeout(streamIdleTimeout);
      if (streamedResponse.statusCode < 200 || streamedResponse.statusCode >= 300) {
        final errBytes = await streamedResponse.stream
            .toBytes()
            .timeout(streamIdleTimeout);
        final errBody = utf8.decode(errBytes, allowMalformed: true);
        throw Exception('API 请求失败 (${streamedResponse.statusCode}): $errBody');
      }

      final buffer = StringBuffer();
      final lines = streamedResponse.stream
          .timeout(
            streamIdleTimeout,
            onTimeout: (sink) {
              sink.addError(
                TimeoutException(
                  '流式响应超时（超过 ${streamIdleTimeout.inMilliseconds >= 1000 ? '${streamIdleTimeout.inSeconds} 秒' : '${streamIdleTimeout.inMilliseconds} 毫秒'}未收到新数据）',
                  streamIdleTimeout,
                ),
              );
              sink.close();
            },
          )
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter());

      await for (final line in lines) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('data:')) continue;
        final payload = trimmed.substring(5).trim();
        if (payload == '[DONE]') break;
        try {
          final jsonMap = jsonDecode(payload);
          if (jsonMap is! Map<String, dynamic>) continue;
          final choices = jsonMap['choices'];
          if (choices is! List || choices.isEmpty) continue;
          final first = choices.first;
          if (first is! Map) continue;
          final delta = first['delta'];
          if (delta is! Map) continue;
          final content = delta['content'];
          if (content is String && content.isNotEmpty) {
            buffer.write(content);
            yield buffer.toString();
          }
        } catch (_) {
          // Ignore keep-alive fragments
        }
      }
    } finally {
      client.close();
    }
  }

  Stream<String> _demoStream({
    required ForkBranch branch,
    required String userAction,
  }) async* {
    final sampleText = _buildDemoResponse(
      branch: branch,
      userAction: userAction,
    );

    final buffer = StringBuffer();
    for (var i = 0; i < sampleText.length; i += 6) {
      final end = (i + 6).clamp(0, sampleText.length);
      buffer.write(sampleText.substring(i, end));
      yield buffer.toString();
      if (demoChunkDelay > Duration.zero) {
        await Future<void>.delayed(demoChunkDelay);
      }
    }
  }

  String _buildDemoResponse({
    required ForkBranch branch,
    required String userAction,
  }) {
    final turnNum = branch.turns.length + 1;
    final actIndex = (turnNum - 1) % 3;
    final cycle = (turnNum - 1) ~/ 3;
    final actionText =
        userAction.trim().isEmpty ? '顺势破局，改写当前走向' : userAction.trim();
    final chapterLabel = branch.chapterTitle.trim().isEmpty
        ? '当前章节'
        : branch.chapterTitle.trim();

    final _DemoActSpec spec;
    switch (branch.novelId) {
      case 'sample_storyfork_001':
        spec = _buildXianxiaDemoAct(
          turnNum: turnNum,
          actIndex: actIndex,
          cycle: cycle,
          actionText: actionText,
        );
        break;
      case 'sample_storyfork_002':
        spec = _buildTangMysteryDemoAct(
          turnNum: turnNum,
          actIndex: actIndex,
          cycle: cycle,
          actionText: actionText,
        );
        break;
      case 'sample_storyfork_003':
        spec = _buildSciFiDemoAct(
          turnNum: turnNum,
          actIndex: actIndex,
          cycle: cycle,
          actionText: actionText,
        );
        break;
      default:
        spec = _buildGenericDemoAct(
          turnNum: turnNum,
          actIndex: actIndex,
          cycle: cycle,
          chapterLabel: chapterLabel,
          actionText: actionText,
        );
        break;
    }

    final header =
        '（免配置演示 · 第 $turnNum 幕 —— 右上角填 Key 即可切换真 AI）';
    final cycleNote = cycle > 0
        ? '\n\n【第 $turnNum 幕 · 局势进入第 ${cycle + 1} 轮深水推演】'
        : '';
    final stateJson = jsonEncode(spec.state);
    final choiceLines = List<String>.generate(
      spec.choices.length,
      (idx) => '${idx + 1}. ${spec.choices[idx]}',
    ).join('\n');

    return '$header\n\n${spec.narrative}$cycleNote\n\n$stateDelimiter\n$stateJson\n\n$choiceDelimiter\n$choiceLines';
  }

  _DemoActSpec _buildXianxiaDemoAct({
    required int turnNum,
    required int actIndex,
    required int cycle,
    required String actionText,
  }) {
    final cycleSuffix = cycle > 0 ? '（第$turnNum幕再起波澜）' : '';
    switch (actIndex) {
      case 0:
        return _DemoActSpec(
          narrative: '''你没有按原著既定的轨迹低头，而是果断选择了：「$actionText」。

这一举动如同一颗石子砸进死水，青云宗外门演武场瞬间鸦雀无声。原本胜券在握的苏清婉神色微僵，显然没料到你竟敢当众掀翻棋盘。空气中的灵压陡然紧绷，四周观望的外门弟子纷纷屏住了呼吸。

几乎在同一瞬间，你掌心那枚沉寂已久的暗绿残玉骤然发出一声清越长鸣，一道常人看不见的淡青丝线从对方腰间养魂佩上硬生生扯断，化作炽热暖流倒灌回你的经脉！

“怎么可能……我的养魂佩？！”苏清婉脸色骤变，下意识后退半步，目光第一次带上了真正的惊疑与忌惮。而高台阴影处，一道冰冷的神识正悄然锁定了你。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '炼气四层·第$turnNum幕破局' : '炼气四层·残玉初醒',
            'location': '青云宗演武场',
            'assets': ['暗绿残玉(觉醒)', '反吸气运'],
            'characters': [
              {
                'name': '苏清婉',
                'attitude': '惊疑忌惮',
                'affinity': (-35 - cycle * 5).clamp(-100, 100),
                'delta': -25,
              },
              {
                'name': '残玉器灵',
                'attitude': '赞赏',
                'affinity': (65 + cycle * 5).clamp(-100, 100),
                'delta': 20,
              },
              {
                'name': '丹霞峰暗探',
                'attitude': '杀意初起',
                'affinity': (-50 - cycle * 5).clamp(-100, 100),
                'delta': -30,
              },
            ],
          },
          choices: [
            '趁热打铁，当众揭穿养魂佩窃取气运的真相$cycleSuffix',
            '见好就收，冷笑撕毁婚书后离场暗查高台神识$cycleSuffix',
            '反向讹诈，要求对方再加十瓶三品聚气丹作赔偿$cycleSuffix',
          ],
        );
      case 1:
        return _DemoActSpec(
          narrative: '''夜风掠过青云宗外门小院，你顺势执行了第二步棋：「$actionText」。

丹霞峰派来盯梢的暗探才刚翻上院墙，便被你提前布下的残玉灵纹反震得闷哼倒退。你没有恋战，借着夜色直奔藏经阁三层——那盏孤灯之下，黑袍人正合上手中残缺的《太虚引气诀》，似笑非笑地抛来一枚玄字铁令。

“演武场上的反杀干得漂亮。”黑袍人指尖轻叩木栏，“三日后外门试炼秘境开启，丹霞峰长老已经在药园设了杀局。你要是敢接这笔交易，我便替你挡下第一波暗箭。”

暗绿残玉在你袖中剧烈震颤，竟与《太虚引气诀》残页遥相呼应，一段尘封口诀悄然浮现识海。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '炼气五层·第$turnNum幕暗涌' : '炼气五层·残诀共鸣',
            'location': '藏经阁三层',
            'assets': ['暗绿残玉(觉醒)', '玄字铁令', '太虚残诀'],
            'characters': [
              {
                'name': '藏经阁黑袍人',
                'attitude': '饶有兴致',
                'affinity': (30 + cycle * 5).clamp(-100, 100),
                'delta': 25,
              },
              {
                'name': '苏清婉',
                'attitude': '暗中戒备',
                'affinity': (-45 - cycle * 5).clamp(-100, 100),
                'delta': -10,
              },
              {
                'name': '残玉器灵',
                'attitude': '跃跃欲试',
                'affinity': (78 + cycle * 4).clamp(-100, 100),
                'delta': 13,
              },
            ],
          },
          choices: [
            '当场运转太虚残诀震慑黑袍人，反客为主谈条件$cycleSuffix',
            '接过玄字铁令，借他之手摸清丹霞峰秘境杀局$cycleSuffix',
            '故意放出假消息，诱使丹霞峰暗探与黑袍人火并$cycleSuffix',
          ],
        );
      default:
        return _DemoActSpec(
          narrative: '''三日后的试炼秘境雾气翻涌，你在上古药园石门前果断出手：「$actionText」。

埋伏在古木后的丹霞峰弟子瞬间阵脚大乱，领头执事刚祭出缚灵索，便被你催动暗绿残玉硬生生吸干灵光。泥土震裂，九叶幽莲在灵泉中央缓缓舒展花瓣，清冷药香直冲云霄。

苏清婉带着内门护卫匆匆赶到时，只看到你立于药园高台之上，掌心托着幽莲，周身灵气已逼近炼气大圆满。她瞳孔骤缩，终于意识到那个任人拿捏的外门废柴，已彻底挣脱了棋盘。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '炼气圆满·第$turnNum幕破境' : '炼气圆满·秘境夺魁',
            'location': '上古药园秘境',
            'assets': ['暗绿残玉(二阶)', '九叶幽莲', '玄字铁令'],
            'characters': [
              {
                'name': '苏清婉',
                'attitude': '彻底动摇',
                'affinity': (-20 + cycle * 5).clamp(-100, 100),
                'delta': 25,
              },
              {
                'name': '丹霞峰执事',
                'attitude': '恼羞成怒',
                'affinity': (-75 - cycle * 3).clamp(-100, 100),
                'delta': -35,
              },
              {
                'name': '藏经阁黑袍人',
                'attitude': '刮目相看',
                'affinity': (55 + cycle * 5).clamp(-100, 100),
                'delta': 25,
              },
            ],
          },
          choices: [
            '正面对决丹霞峰执事，借秘境灵泉当场冲击筑基$cycleSuffix',
            '将九叶幽莲一分为二，借机拉拢黑袍人共查宗门黑幕$cycleSuffix',
            '当众把残缺养魂佩碎片抛给苏清婉，逼她交代幕后主使$cycleSuffix',
          ],
        );
    }
  }

  _DemoActSpec _buildTangMysteryDemoAct({
    required int turnNum,
    required int actIndex,
    required int cycle,
    required String actionText,
  }) {
    final cycleSuffix = cycle > 0 ? '（第$turnNum幕新线索）' : '';
    switch (actIndex) {
      case 0:
        return _DemoActSpec(
          narrative: '''秋雨拍打着崇仁坊的窗棂，你没有束手就擒，而是果断选择了：「$actionText」。

裴砚指尖一挑，将青铜浑天仪危宿三度齿缝里夹着的那缕织金鲛绡迎着烛火举起。原本按住刀柄的大理寺司直目光骤然一凝，迈出的半步硬生生止在门槛之前。

“机巧司少卿死前最后拨动过浑天仪，”裴砚声音沉稳，“而这缕鲛绡，只有平康坊南曲与东宫内侍才用得起。你若此刻斩我，天亮前太极宫水脉失守的罪名，便只能由大理寺一力承担。”

门外四名佩刀武侯面面相觑，铜壶滴漏在死寂中重新滴下一声清脆水响。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '不良人·第$turnNum幕反客为主' : '不良人·绝境翻盘',
            'location': '崇仁坊机巧司',
            'assets': ['织金鲛绡', '太极宫水脉密卷', '青铜浑天仪拓印'],
            'characters': [
              {
                'name': '大理寺司直',
                'attitude': '暂且存疑',
                'affinity': (5 + cycle * 5).clamp(-100, 100),
                'delta': 30,
              },
              {
                'name': '机巧司暗桩',
                'attitude': '暗中窥伺',
                'affinity': (-40 - cycle * 5).clamp(-100, 100),
                'delta': -20,
              },
              {
                'name': '平康坊花魁',
                'attitude': '深藏不露',
                'affinity': (10 + cycle * 3).clamp(-100, 100),
                'delta': 10,
              },
            ],
          },
          choices: [
            '逼大理寺司直立下军令状，连夜共赴平康坊拿人$cycleSuffix',
            '借浑天仪危宿刻度反推暗渠机关，孤身先探南曲地底$cycleSuffix',
            '故意放出少卿留有遗书的风声，引幕后东宫内侍自露马脚$cycleSuffix',
          ],
        );
      case 1:
        return _DemoActSpec(
          narrative: '''子时三刻，你顺着漕渠暗涵潜入平康坊南曲地底，并果断施行了：「$actionText」。

头顶丝竹管弦尚未散去，脚下三丈深的砖石涵洞内，巨大的铜枢齿轮每隔七息便发出沉闷咬合声。火折子照亮石壁的那一刻，裴砚与随行潜入的大理寺司直同时倒吸一口凉气——整条地下暗渠竟被改造成了联动浑天仪的巨型水力引信！

暗渠尽头传来急促脚步声，一名身披绯袍的东宫内侍正命死士搬运火油铜罐，见到火光瞬间拔剑厉喝。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '不良人·第$turnNum幕直捣巢穴' : '不良人·暗渠破局',
            'location': '平康坊地底暗渠',
            'assets': ['水脉密卷', '铜枢钥匙', '织金鲛绡'],
            'characters': [
              {
                'name': '大理寺司直',
                'attitude': '并肩作战',
                'affinity': (38 + cycle * 5).clamp(-100, 100),
                'delta': 33,
              },
              {
                'name': '东宫内侍',
                'attitude': '杀心大起',
                'affinity': (-70 - cycle * 4).clamp(-100, 100),
                'delta': -40,
              },
              {
                'name': '平康坊花魁',
                'attitude': '暗中递信',
                'affinity': (28 + cycle * 4).clamp(-100, 100),
                'delta': 18,
              },
            ],
          },
          choices: [
            '与大理寺司直正面冲杀，当场生擒东宫内侍夺取密令$cycleSuffix',
            '卡死水闸铜枢逆转齿轮，借暗渠急流冲散死士阵型$cycleSuffix',
            '顺着通风井点燃信号烟火，诱使金吾卫大军封锁整座南曲$cycleSuffix',
          ],
        );
      default:
        return _DemoActSpec(
          narrative: '''黎明前的雨势骤急，你在太极宫水门前押上全部筹码：「$actionText」。

浑天仪最后一道星轨在铜匣中归位，原本指向宫城水脉的引信被强行偏转至护城河外。大理寺司直手持联名急报率武侯合围，东宫内侍面如死灰，怀中滚落一枚刻着天宝旧印的鱼符。

裴砚抹去眉梢雨水，望向远处渐亮的朱雀大街——这一局虽保住了长安夜安，可那枚旧印背后牵出的，分明是更深一层朝堂暗潮。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '不良人·第$turnNum幕余波未平' : '不良人·长安解危',
            'location': '太极宫水门外',
            'assets': ['天宝旧印鱼符', '机巧司密档', '大理寺腰牌'],
            'characters': [
              {
                'name': '大理寺司直',
                'attitude': '深表敬佩',
                'affinity': (66 + cycle * 4).clamp(-100, 100),
                'delta': 28,
              },
              {
                'name': '东宫内侍',
                'attitude': '彻底溃败',
                'affinity': (-90 - cycle * 2).clamp(-100, 100),
                'delta': -20,
              },
              {
                'name': '平康坊花魁',
                'attitude': '托付密信',
                'affinity': (48 + cycle * 4).clamp(-100, 100),
                'delta': 20,
              },
            ],
          },
          choices: [
            '手持天宝旧印直闯朝堂，当着百官面彻查幕后主谋$cycleSuffix',
            '将鱼符暂交大理寺司直封存，暗中循线索追查平康坊暗线$cycleSuffix',
            '假意称病隐退不良人，反向钓鱼引出真正执棋者$cycleSuffix',
          ],
        );
    }
  }

  _DemoActSpec _buildSciFiDemoAct({
    required int turnNum,
    required int actIndex,
    required int cycle,
    required String actionText,
  }) {
    final cycleSuffix = cycle > 0 ? '（第$turnNum幕深空异变）' : '';
    switch (actIndex) {
      case 0:
        return _DemoActSpec(
          narrative: '''冷白应急灯在生态穹顶下微微闪烁，苏航没有回应广播，而是果断执行了：「$actionText」。

你迅速切断第七冬眠舱的本地语音回传，顺手将主控台上的匿名琥珀色警告转存进腕带终端。便携光谱仪的读数骤然跳红——气压舱门外的空气温度只有零下十二度，而那个自称“舰长”的脚步声却丝毫没有呼出白雾的热成像特征。

“七号舱工程师，你的生命体征偏高，开门让我检查一下。”门外的声音温和依旧，却在尾音处夹杂了一丝极轻微的声纹重影——第四十二号样本正在模仿人类的语调试探你的防线！''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '苏航·第$turnNum幕高度戒备' : '苏航·脱离冬眠',
            'location': '烛龙号第七冬眠舱',
            'assets': ['便携光谱仪', '匿名警告日志', '工程权限腕带'],
            'characters': [
              {
                'name': '第四十二号样本',
                'attitude': '伪装试探',
                'affinity': (-55 - cycle * 5).clamp(-100, 100),
                'delta': -30,
              },
              {
                'name': '匿名警报源',
                'attitude': '暗中协助',
                'affinity': (45 + cycle * 5).clamp(-100, 100),
                'delta': 25,
              },
              {
                'name': '烛龙号副脑',
                'attitude': '待机受限',
                'affinity': (15 + cycle * 3).clamp(-100, 100),
                'delta': 10,
              },
            ],
          },
          choices: [
            '拉响生态穹顶减压警报，逼第四十二号样本现出原形$cycleSuffix',
            '从植物保育舱维修风道潜出，绕道抢占导航密钥中继站$cycleSuffix',
            '用离线合成器伪造舰长指令，反向诱导样本走向气闸舱$cycleSuffix',
          ],
        );
      case 1:
        return _DemoActSpec(
          narrative: '''蕨类植物槽后的冷雾尚未散尽，你借着低重力走廊推进了下一步：「$actionText」。

钢化玻璃门外的黑影猛地一滞，热成像画面里，它的轮廓像液态银般拉长，随即顺着天花板管线悄无声息滑向舰桥方向。苏航趁机接入中继节点，屏幕瞬间刷出三百年前的真实航行日志——烛龙号并未偏航，而是有人在休眠第百年时主动修改了天苑四星图坐标！

腕带终端再次弹出匿名讯息：“导航密钥分藏在反应堆核心与舰桥黑匣子，它已经察觉你在逆向追踪。”''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '苏航·第$turnNum幕潜行破译' : '苏航·星图解密',
            'location': '环形植物保育舱',
            'assets': ['便携光谱仪', '百年航行日志', '中继覆写芯片'],
            'characters': [
              {
                'name': '第四十二号样本',
                'attitude': '暴露敌意',
                'affinity': (-75 - cycle * 4).clamp(-100, 100),
                'delta': -20,
              },
              {
                'name': '匿名警报源',
                'attitude': '信任提升',
                'affinity': (65 + cycle * 4).clamp(-100, 100),
                'delta': 20,
              },
              {
                'name': '烛龙号副脑',
                'attitude': '局部解锁',
                'affinity': (35 + cycle * 4).clamp(-100, 100),
                'delta': 20,
              },
            ],
          },
          choices: [
            '强行超载反应堆电磁脉冲，正面重创第四十二号样本$cycleSuffix',
            '先唤醒真正舰长的备用冬眠舱，联手夺回舰桥控制权$cycleSuffix',
            '改写生态舱温控与重力参数，把整条走廊变成捕捉陷阱$cycleSuffix',
          ],
        );
      default:
        return _DemoActSpec(
          narrative: '''舰桥环形舷窗外，赭石色气态巨行星的冰晶光环缓缓旋转，苏航在主控台前敲下最终指令：「$actionText」。

气压闸门轰然闭合，第四十二号样本被强磁力场死死压制在观测隔离舱内，发出刺耳的金属共振声。随着导航密钥重新校验通过，烛龙号副脑恢复绿灯，六千具冬眠舱的生命维持曲线重新归于平稳。

然而主控台最底行却浮现出一条来自深空坐标的回执——匿名警报源的署名，竟然是“第七冬眠舱 · 未来轮值记录”。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '苏航·第$turnNum幕掌控舰桥' : '苏航·重掌方舟',
            'location': '烛龙号主舰桥',
            'assets': ['导航密钥', '磁约束隔离记录', '深空回执坐标'],
            'characters': [
              {
                'name': '第四十二号样本',
                'attitude': '受控蛰伏',
                'affinity': (-60 + cycle * 4).clamp(-100, 100),
                'delta': 15,
              },
              {
                'name': '匿名警报源',
                'attitude': '身份成谜',
                'affinity': (78 + cycle * 3).clamp(-100, 100),
                'delta': 13,
              },
              {
                'name': '烛龙号副脑',
                'attitude': '完全授权',
                'affinity': (82 + cycle * 3).clamp(-100, 100),
                'delta': 47,
              },
            ],
          },
          choices: [
            '立即启动跃迁引擎脱离巨行星轨道，强行回归原定航线$cycleSuffix',
            '对隔离舱内的第四十二号样本展开深度光谱审讯，查清来历$cycleSuffix',
            '循着深空回执坐标发送反向握手信号，揭开匿名警报源真相$cycleSuffix',
          ],
        );
    }
  }

  _DemoActSpec _buildGenericDemoAct({
    required int turnNum,
    required int actIndex,
    required int cycle,
    required String chapterLabel,
    required String actionText,
  }) {
    final cycleSuffix = cycle > 0 ? '（第$turnNum幕进阶）' : '';
    switch (actIndex) {
      case 0:
        return _DemoActSpec(
          narrative: '''在《$chapterLabel》的紧要关头，你没有顺着原有轨迹妥协，而是果断选择了：「$actionText」。

这一步出人意料的变招瞬间打破了场上的微妙平衡。原本占据主动的对手神色一沉，周围旁观者的议论声戛然而止，所有人的目光都重新聚焦到了你的身上。

你敏锐地捕捉到对方话语里的微小破绽，原本看似无解的困局，正因你的强硬介入撕开了一道可供反击的缺口。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '破局者·第$turnNum幕反制' : '破局者·初占先机',
            'location': chapterLabel.length > 8
                ? chapterLabel.substring(0, 8)
                : chapterLabel,
            'assets': ['关键破绽', '场内主动权'],
            'characters': [
              {
                'name': '在场对手',
                'attitude': '暗自戒备',
                'affinity': (-30 - cycle * 5).clamp(-100, 100),
                'delta': -20,
              },
              {
                'name': '潜在盟友',
                'attitude': '另眼相看',
                'affinity': (25 + cycle * 5).clamp(-100, 100),
                'delta': 20,
              },
            ],
          },
          choices: [
            '趁对手阵脚未稳，直接亮出底牌正面施压$cycleSuffix',
            '暂缓锋芒，顺着刚才的破绽暗中查探幕后关联$cycleSuffix',
            '反手抛出一个更大筹码，将局势引向完全意料之外的方向$cycleSuffix',
          ],
        );
      case 1:
        return _DemoActSpec(
          narrative: '''顺着《$chapterLabel》翻开的暗线，你毫不犹豫地落下第二枚棋子：「$actionText」。

原本躲在暗处观望的势力终于按捺不住，一名知情者在拐角处悄悄拦住你的去路，低声递来一份足以逆转风评的隐秘线索。与此同时，对手也开始紧急调动人手试图封锁消息，空气里的火药味愈发浓重。

你收好线索，意识到下一回合便是决定整段剧情走向的真正分水岭。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '破局者·第$turnNum幕执棋' : '破局者·暗线收网',
            'location': '风波中心',
            'assets': ['关键破绽', '隐秘线索', '场内主动权'],
            'characters': [
              {
                'name': '在场对手',
                'attitude': '焦躁不安',
                'affinity': (-48 - cycle * 4).clamp(-100, 100),
                'delta': -18,
              },
              {
                'name': '潜在盟友',
                'attitude': '主动示好',
                'affinity': (48 + cycle * 4).clamp(-100, 100),
                'delta': 23,
              },
            ],
          },
          choices: [
            '公开隐秘线索，当众撕开对手精心维持的假面$cycleSuffix',
            '与潜在盟友达成秘密约定，布下连环局请君入瓮$cycleSuffix',
            '故意将计就计卖个破绽，逼出更深一层的幕后推手$cycleSuffix',
          ],
        );
      default:
        return _DemoActSpec(
          narrative: '''局势在《$chapterLabel》的余波中彻底引爆，你抓准时机完成了关键一击：「$actionText」。

随着真相与筹码同时摊在台面上，原本一边倒的局面彻底逆转。对手再也无法维持从容，不得不步步后退；而先前持观望态度的众人纷纷转向，新的秩序与更大的舞台正在你面前缓缓展开。''',
          state: {
            'protagonistStatus':
                cycle > 0 ? '破局者·第$turnNum幕定鼎' : '破局者·逆转乾坤',
            'location': '新局起点',
            'assets': ['铁证筹码', '盟友信任', '破局威望'],
            'characters': [
              {
                'name': '在场对手',
                'attitude': '被迫退让',
                'affinity': (-65 + cycle * 4).clamp(-100, 100),
                'delta': -17,
              },
              {
                'name': '潜在盟友',
                'attitude': '坚定同行',
                'affinity': (72 + cycle * 4).clamp(-100, 100),
                'delta': 24,
              },
            ],
          },
          choices: [
            '乘胜追击，彻底清算对手遗留的所有隐患$cycleSuffix',
            '稳固现有成果，与盟友复盘全局准备下一阶段布局$cycleSuffix',
            '出人意料地向对手抛出橄榄枝，将其转化为新的暗棋$cycleSuffix',
          ],
        );
    }
  }
}

class _DemoActSpec {
  final String narrative;
  final Map<String, Object?> state;
  final List<String> choices;

  const _DemoActSpec({
    required this.narrative,
    required this.state,
    required this.choices,
  });
}
