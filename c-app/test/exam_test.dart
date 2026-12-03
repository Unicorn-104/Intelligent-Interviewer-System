import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/core/network/api_client.dart';
import 'package:intelligent_interviewer/core/network/api_exception.dart';
import 'package:intelligent_interviewer/features/auth/domain/auth_session.dart';
import 'package:intelligent_interviewer/features/exams/data/exam_api.dart';
import 'package:intelligent_interviewer/features/exams/data/exam_draft_store.dart';
import 'package:intelligent_interviewer/features/exams/domain/exam_question.dart';
import 'package:intelligent_interviewer/features/exams/presentation/exam_controller.dart';
import 'package:intelligent_interviewer/features/exams/presentation/exam_screen.dart';
import 'package:intelligent_interviewer/theme/app_theme.dart';

class _RealHttpOverrides extends HttpOverrides {}

Map<String, dynamic> _paper() => {
  'recordId': 8,
  'status': 1,
  'paperName': '软件工程基础笔试',
  'positionTitle': '软件开发工程师',
  'remainingSec': 600,
  'questions': [
    {
      'questionId': 1,
      'type': 1,
      'content': '请选择正确的数据结构。',
      'score': 5,
      'options': ['队列', '堆栈'],
      'answer': '',
    },
    {
      'questionId': 2,
      'type': 2,
      'content': '请选择适合团队协作的做法。',
      'score': 10,
      'options': [
        {'key': 'A', 'text': '代码评审'},
        {'key': 'B', 'text': '自动化测试'},
      ],
      'answer': '',
    },
    {
      'questionId': 3,
      'type': 3,
      'content': '测试可以帮助发现缺陷。',
      'score': 5,
      'answer': '对',
    },
    {
      'questionId': 4,
      'type': 4,
      'content': '请描述一次问题定位过程。',
      'score': 20,
      'answer': '',
    },
    {
      'questionId': 5,
      'type': 5,
      'content': '请实现字符串反转函数，并说明思路。',
      'score': 30,
      'answer': '',
    },
  ],
};

class _Drafts extends ExamDraftStore {
  _Drafts() : super(backend: 'https://example.test/prod-api', userId: 12);
  Map<int, String> local = {};
  bool fail = false;
  @override
  Future<Map<int, String>> read(int recordId) async => Map.of(local);
  @override
  Future<void> write(int recordId, Map<int, String> answers) async {
    if (fail) throw const FileSystemException();
    local = Map.of(answers);
  }

  @override
  Future<void> clear(int recordId) async {
    local.clear();
  }
}

class _Api extends ExamApi {
  _Api() : super(ApiClient(), 'synthetic');
  Map<String, dynamic> info = {
    'scheduleId': 24,
    'paperName': '软件工程基础笔试',
    'status': 1,
    'openNow': true,
    'questionCount': 5,
    'durationMin': 10,
    'totalScore': 70,
    'maxAttempts': 1,
    'forceDualCamera': 1,
    'startAt': '2026-12-01 09:00:00',
    'endAt': '2026-12-01 19:00:00',
  };
  Map<String, dynamic> paper = _paper();
  int starts = 0, saves = 0, submits = 0;
  bool failSave = false, failSubmit = false;
  Object? entryError;
  Completer<Map<String, dynamic>>? startGate, saveGate;
  Map<String, dynamic>? saveResult;
  List<Map<String, dynamic>> saved = [], submitted = [];
  @override
  Future<Map<String, dynamic>> entry(int scheduleId) async {
    if (entryError != null) throw entryError!;
    return Map.of(info);
  }

  @override
  Future<Map<String, dynamic>> start(int scheduleId) async {
    starts++;
    return startGate == null ? Map.of(paper) : startGate!.future;
  }

  @override
  Future<Map<String, dynamic>> save(
    int recordId,
    List<Map<String, dynamic>> answers,
  ) async {
    saves++;
    saved = answers;
    if (failSave) throw const ApiException('连接超时');
    if (saveGate != null) return saveGate!.future;
    return saveResult ??
        {'recordId': 8, 'saved': answers.length, 'remainingSec': 590};
  }

  @override
  Future<Map<String, dynamic>> submit(
    int recordId,
    List<Map<String, dynamic>> answers,
  ) async {
    submits++;
    submitted = answers;
    if (failSubmit) throw const ApiException('连接超时');
    return {
      'recordId': 8,
      'status': 2,
      'submitted': true,
      'paperName': '软件工程基础笔试',
      'passStatus': 2,
    };
  }
}

void main() {
  ExamController create(_Api api, {_Drafts? drafts, DateTime Function()? now}) {
    final c = ExamController(
      api: api,
      scheduleId: 24,
      drafts: drafts ?? _Drafts(),
      now: now,
    );
    addTearDown(() {
      c.dispose();
      api.client.close();
    });
    return c;
  }

  test('笔试协议使用当前网关和登录身份，保存及交卷内容与服务端字段一致', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final client = ApiClient(
      httpClient: _RealHttpOverrides().createHttpClient(null),
      baseUrl: 'http://127.0.0.1:${server.port}/prod-api',
    );
    final requests = <String>[];
    final bodies = <Map>[];
    final errors = <Object>[];
    final subscription = server.listen((request) async {
      try {
        requests.add('${request.method} ${request.uri.path}');
        expect(request.headers.value('authorization'), 'Bearer synthetic');
        if (request.method == 'POST') {
          final raw = await utf8.decoder.bind(request).join();
          if (raw.isNotEmpty) bodies.add(jsonDecode(raw) as Map);
        }
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'code': 200,
            'data': {'recordId': 8},
          }),
        );
      } catch (e) {
        errors.add(e);
      }
      await request.response.close();
    });
    try {
      final api = ExamApi(client, 'synthetic');
      await api.entry(24);
      await api.start(24);
      final answers = [
        {'questionId': 1, 'content': 'A,B'},
      ];
      await api.save(8, answers);
      await api.submit(8, answers);
      expect(requests, [
        'GET /prod-api/candidate/exam/schedule/24',
        'POST /prod-api/candidate/exam/schedule/24/start',
        'POST /prod-api/candidate/exam/record/8/save',
        'POST /prod-api/candidate/exam/record/8/submit',
      ]);
      expect(bodies, [
        {'answers': answers},
        {'answers': answers},
      ]);
      expect(errors, isEmpty);
    } finally {
      client.close();
      await subscription.cancel();
      await server.close(force: true);
    }
  });

  test('点击即开考且不要求机位，重复进入不发起第二次开考', () async {
    final api = _Api();
    final c = create(api);
    await c.enter();
    await c.enter();
    expect(api.starts, 1);
    expect(c.phase, ExamPhase.answering);
    expect(c.questions.length, 5);
    expect(c.remainingSec, inInclusiveRange(598, 600));
    expect(c.answers[3], '对');
    expect(c.answeredCount, 1);
  });

  test('读取介绍页不发起开考，点击开始后才获取试题', () async {
    final api = _Api();
    final c = create(api);
    await c.load();
    expect(c.phase, ExamPhase.preparation);
    expect(api.starts, 0);
    expect(c.recordId, isNull);
    await c.enter();
    expect(c.phase, ExamPhase.answering);
    expect(api.starts, 1);
  });

  test('未开放、取消和已作废不创建考试记录', () async {
    for (final info in [
      {'status': 1, 'openNow': false, 'startAt': '2099-01-01 00:00:00'},
      {'status': 3, 'openNow': true},
      {'status': 1, 'recordId': 8, 'recordStatus': 3},
    ]) {
      final api = _Api()..info = info;
      final c = create(api);
      await c.enter();
      expect(c.phase, ExamPhase.blocked);
      expect(api.starts, 0);
    }
  });

  test('开考返回空题目时说明试卷问题，不误报网络错误', () async {
    final api = _Api();
    api.paper['questions'] = [];
    api.paper['questionCount'] = 0;
    final c = create(api);
    await c.enter();
    expect(c.phase, ExamPhase.awaitingQuestions);
    expect(c.recordId, 8);
    expect(c.error, contains('未获取到本场试题'));
    expect(api.saves, 0);
    expect(api.submits, 0);
  });

  test('服务器原记录补齐题目后可重新获取进入答题，不发送答案或交卷', () async {
    final api = _Api();
    api.paper['questions'] = [];
    final c = create(api);
    await c.enter();
    expect(c.phase, ExamPhase.awaitingQuestions);
    api.info.addAll({'recordId': 8, 'recordStatus': 1});
    api.paper = _paper();
    await c.enter();
    expect(c.phase, ExamPhase.answering);
    expect(c.recordId, 8);
    expect(api.saves, 0);
    expect(api.submits, 0);
  });

  test('后端返回空试卷业务错误时保留可执行提示', () async {
    final api = _Api()
      ..entryError = const ApiException('本场笔试尚未生成题目，请联系招聘者检查试卷', code: 500);
    final c = create(api);
    await c.enter();
    expect(c.error, contains('尚未生成题目'));
    expect(c.error, isNot(contains('网络')));
  });

  test('权限和登录失效错误显示用户可理解的信息', () async {
    final api = _Api()..entryError = const ApiException('expired', code: 401);
    final c = create(api);
    await c.enter();
    expect(c.error, '登录已失效，请重新登录');
    expect(api.starts, 0);
  });

  test('已交卷直接查看真实结果，不重新进入答题', () async {
    final api = _Api()
      ..info.addAll({'recordId': 8, 'recordStatus': 4, 'openNow': false})
      ..paper = {
        'recordId': 8,
        'status': 4,
        'submitted': true,
        'earnedScore': 80,
        'passStatus': 1,
      };
    final c = create(api);
    await c.enter();
    expect(c.phase, ExamPhase.finished);
    expect(c.result['earnedScore'], 80);
  });

  test('失败保存保留本机草稿，成功保存只发送试卷内题目', () async {
    final drafts = _Drafts();
    final api = _Api()..failSave = true;
    final c = create(api, drafts: drafts);
    await c.enter();
    c.setAnswer(1, 'A');
    c.setAnswer(999, 'bad');
    await c.save();
    expect(c.dirty, true);
    expect(drafts.local[1], 'A');
    expect(drafts.local.containsKey(3), false);
    expect(c.error, isNotNull);
    api.failSave = false;
    await c.save();
    expect(c.dirty, false);
    expect(drafts.local, isEmpty);
    expect(api.saved.first, {'questionId': 1, 'content': 'A'});
    expect(api.saved.any((a) => a['questionId'] == 999), false);
  });

  test('保存中继续输入不会被旧响应覆盖，后续可同步新答案', () async {
    final api = _Api();
    final c = create(api);
    await c.enter();
    c.setAnswer(1, 'A');
    api.saveGate = Completer();
    final save = c.save();
    await Future<void>.delayed(Duration.zero);
    c.setAnswer(1, 'B');
    api.saveGate!.complete({'recordId': 8, 'saved': 5, 'remainingSec': 580});
    await save;
    expect(c.answers[1], 'B');
    expect(c.dirty, true);
    api.saveGate = null;
    await c.save();
    expect(c.dirty, false);
  });

  for (final savedCount in [0, 2, -1]) {
    test('保存数量为 $savedCount 时保留未同步标记和本机答案，重试成功后清除备份', () async {
      final drafts = _Drafts();
      final api = _Api()
        ..saveResult = {
          'recordId': 8,
          'saved': savedCount,
          'remainingSec': 580,
        };
      final c = create(api, drafts: drafts);
      await c.enter();
      c.setAnswer(1, 'B');
      c.setAnswer(4, '合成作答');
      await c.save();
      expect(c.dirty, true);
      expect(c.error, contains('未全部同步'));
      expect(c.answers[1], 'B');
      expect(drafts.local, {1: 'B', 4: '合成作答'});
      api.saveResult = null;
      await c.save();
      expect(c.dirty, false);
      expect(c.error, isNull);
      expect(drafts.local, isEmpty);
      expect(api.saved.first['content'], 'B');
    });
  }

  test('保存数量完整但剩余时间缺失时不确认同步或清除本机备份', () async {
    final drafts = _Drafts();
    final api = _Api()..saveResult = {'recordId': 8, 'saved': 5};
    final c = create(api, drafts: drafts);
    await c.enter();
    c.setAnswer(1, 'B');
    await c.save();
    expect(c.dirty, true);
    expect(drafts.local[1], 'B');
    expect(c.error, isNotNull);
  });

  test('恢复本机未同步答案并保留服务端其他答案', () async {
    final drafts = _Drafts()..local = {1: 'B', 99: 'not in paper'};
    final c = create(_Api(), drafts: drafts);
    await c.enter();
    expect(c.answers[1], 'B');
    expect(c.answers[3], '对');
    expect(c.answers.containsKey(99), false);
    expect(c.dirty, true);
  });

  test('保存返回已交卷时核对状态，不紧接着重复交卷', () async {
    final api = _Api();
    final c = create(api);
    await c.enter();
    c.setAnswer(1, 'A');
    api.saveGate = Completer();
    final saving = c.save();
    await Future<void>.delayed(Duration.zero);
    final submitting = c.submit();
    api.saveGate!.completeError(const ApiException('已交卷，不能继续作答'));
    await saving;
    await submitting;
    expect(c.uncertain, true);
    expect(api.submits, 0);
  });

  test('交卷超时先核对记录，已交卷时不重发', () async {
    final api = _Api()..failSubmit = true;
    final c = create(api);
    await c.enter();
    c.setAnswer(4, '合成答案');
    await c.submit();
    await c.submit();
    expect(api.submits, 1);
    expect(c.uncertain, true);
    expect(c.editable, false);
    api.info.addAll({'recordId': 8, 'recordStatus': 2});
    api.paper = {'recordId': 8, 'status': 2, 'submitted': true};
    await c.reconcile();
    expect(c.phase, ExamPhase.finished);
    expect(api.submits, 1);
  });

  test('核对仍未交卷时恢复编辑，保留答案后允许再次确认', () async {
    final api = _Api()..failSubmit = true;
    final c = create(api);
    await c.enter();
    c.setAnswer(1, 'B');
    await c.submit();
    api.info.addAll({'recordId': 8, 'recordStatus': 1});
    await c.reconcile();
    expect(c.uncertain, false);
    expect(c.answers[1], 'B');
    api.failSubmit = false;
    await c.submit();
    expect(c.phase, ExamPhase.finished);
  });

  testWidgets('超时停止编辑并通过保存接口执行后端自动交卷规则', (tester) async {
    var time = DateTime(2026, 12, 1, 10);
    final api = _Api();
    final c = create(api, now: () => time);
    await c.enter();
    c.setAnswer(1, 'A');
    api.saveResult = {
      'recordId': 8,
      'status': 2,
      'submitted': true,
      'auto': true,
    };
    time = time.add(const Duration(minutes: 11));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(c.editable, false);
    expect(c.phase, ExamPhase.finished);
    expect(api.submits, 0);
    expect(api.saved.first['content'], 'A');
  });

  test('关闭后迟到的开考响应不创建定时器或刷新界面', () async {
    final api = _Api()..startGate = Completer();
    final c = ExamController(api: api, scheduleId: 24, drafts: _Drafts());
    final entering = c.enter();
    await Future<void>.delayed(Duration.zero);
    c.dispose();
    api.startGate!.complete(_paper());
    await entering;
    expect(c.questions, isEmpty);
    api.client.close();
  });

  test('兼容选项数组、映射、多选历史格式和判断题', () {
    final q = ExamQuestion.fromJson({
      'questionId': 1,
      'type': 2,
      'content': '题目',
      'options': {'A': '选项甲', 'B': '选项乙'},
    });
    expect(q.selected('BA'), {'A', 'B'});
    expect(q.selected('["A","B"]'), {'A', 'B'});
    final judge = ExamQuestion.fromJson({
      'questionId': 2,
      'type': 3,
      'content': '题目',
    });
    expect(judge.selected('错'), {'B'});
    expect(
      () => ExamQuestion.fromJson({
        'questionId': 2,
        'type': 10,
        'content': 'bad',
      }),
      throwsFormatException,
    );
  });

  const session = AuthSession(
    token: 'synthetic',
    userId: 12,
    userName: 'test',
    nickName: '测试',
  );

  testWidgets('已开始的笔试先展示真实信息，点击继续后才续考', (tester) async {
    final api = _Api()..info.addAll({'recordId': 8, 'recordStatus': 1});
    final c = create(api);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ExamScreen(session: session, scheduleId: 24, controller: c),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('考试须知'), findsOneWidget);
    expect(find.text('进行中'), findsOneWidget);
    expect(api.starts, 0);
    await tester.ensureVisible(find.text('继续答题'));
    await tester.tap(find.text('继续答题'));
    await tester.pumpAndSettle();
    expect(c.phase, ExamPhase.answering);
    expect(api.starts, 1);
    await c.submit();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  if (const bool.fromEnvironment('EXAM_UI_QA')) {
    testWidgets('渲染笔试介绍与判断题页面用于视觉检查', (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(() async {
        for (final family in ['Ahem', 'Roboto', 'Microsoft YaHei']) {
          final font = FontLoader(family);
          font.addFont(
            File(
              'C:/Windows/Fonts/msyh.ttc',
            ).readAsBytes().then((b) => b.buffer.asByteData()),
          );
          await font.load();
        }
        final icons = FontLoader('MaterialIcons');
        icons.addFont(
          File(
            'E:/Env/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes().then((b) => b.buffer.asByteData()),
        );
        await icons.load();
      });
      final api = _Api();
      final c = create(api);
      final qaTheme = AppTheme.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: qaTheme.copyWith(
            textTheme: qaTheme.textTheme.apply(fontFamily: 'Microsoft YaHei'),
            appBarTheme: qaTheme.appBarTheme.copyWith(
              titleTextStyle: qaTheme.appBarTheme.titleTextStyle?.copyWith(
                fontFamily: 'Microsoft YaHei',
              ),
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: qaTheme.filledButtonTheme.style?.copyWith(
                textStyle: const WidgetStatePropertyAll(
                  TextStyle(fontFamily: 'Microsoft YaHei', fontSize: 17),
                ),
              ),
            ),
          ),
          home: ExamScreen(session: session, scheduleId: 24, controller: c),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> capture(String name) async {
        final boundary = tester.allRenderObjects
            .whereType<RenderRepaintBoundary>()
            .first;
        await tester.runAsync(() async {
          final picture = await boundary.toImage(pixelRatio: 2);
          final bytes = await picture.toByteData(format: ImageByteFormat.png);
          await Directory('build/exam-ui-qa').create(recursive: true);
          await File(
            'build/exam-ui-qa/$name.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          picture.dispose();
        });
      }

      await capture('preparation');
      await tester.ensureVisible(find.text('开始笔试'));
      await tester.tap(find.text('开始笔试'));
      await tester.pumpAndSettle();
      c.selectQuestion(2);
      await tester.pumpAndSettle();
      await capture('answering');
      await c.submit();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  test('自定义有选项题兼容单选、多选历史答案，无选项题继续文本作答', () {
    final custom = ExamQuestion.fromJson({
      'questionId': 6,
      'type': 6,
      'content': '按题意作答',
      'options': ['甲', '乙', '丙'],
    });
    expect(custom.hasChoices, true);
    expect(custom.allowsMultiple, true);
    expect(custom.selected('A'), {'A'});
    expect(custom.selected('CA'), {'A', 'C'});
    expect(custom.selected('A,C'), {'A', 'C'});
    expect(custom.selected('["A","C"]'), {'A', 'C'});
    final written = ExamQuestion.fromJson({
      'questionId': 7,
      'type': 6,
      'content': '请说明理由',
    });
    expect(written.hasChoices, false);
    expect(written.allowsMultiple, false);
    final single = ExamQuestion.fromJson({
      'questionId': 8,
      'type': 1,
      'content': '单选题',
      'options': ['甲', '乙'],
    });
    expect(single.allowsMultiple, false);
  });

  testWidgets('自定义题多项选择、取消、恢复及保存，保存失败不会显示已同步', (tester) async {
    final api = _Api();
    api.paper['questions'] = [
      {
        'questionId': 6,
        'type': 6,
        'content': '请选择所有适用项',
        'options': ['代码评审', '自动测试', '静态检查'],
        'answer': 'AC',
      },
    ];
    final drafts = _Drafts();
    final c = create(api, drafts: drafts);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ExamScreen(session: session, scheduleId: 24, controller: c),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('考试须知'), findsOneWidget);
    expect(api.starts, 0);
    await tester.ensureVisible(find.text('开始笔试'));
    await tester.tap(find.text('开始笔试'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_box), findsNWidgets(2));
    await tester.ensureVisible(find.text('B  自动测试'));
    await tester.tap(find.text('B  自动测试'));
    await tester.pump();
    expect(c.answers[6], 'A,B,C');
    await tester.tap(find.text('A  代码评审'));
    await tester.pump();
    expect(c.answers[6], 'B,C');
    api.saveResult = {'recordId': 8, 'saved': 0, 'remainingSec': 590};
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(c.dirty, true);
    expect(drafts.local[6], 'B,C');
    expect(find.text('答案已同步'), findsNothing);
    expect(find.text('保存状态需确认'), findsOneWidget);
    api.saveResult = null;
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(api.saved, [
      {'questionId': 6, 'content': 'B,C'},
    ]);
    expect(c.dirty, false);
    expect(find.text('答案已同步'), findsOneWidget);
    await c.submit();
    await tester.pumpAndSettle();
    expect(api.submitted, [
      {'questionId': 6, 'content': 'B,C'},
    ]);
    expect(find.text('交卷成功'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final width in [320.0, 393.0]) {
    testWidgets('笔试在 $width 宽度支持选择、答题卡、键盘和交卷确认', (tester) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _Api();
      final c = create(api);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.3)),
            child: child!,
          ),
          home: ExamScreen(session: session, scheduleId: 24, controller: c),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('在线笔试'), findsOneWidget);
      expect(find.text('机位检测'), findsNothing);
      expect(find.text('考试须知'), findsOneWidget);
      expect(api.starts, 0);
      await tester.ensureVisible(find.text('开始笔试'));
      await tester.tap(find.text('开始笔试'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('A  队列'));
      await tester.tap(find.text('A  队列'));
      await tester.pump();
      expect(c.answers[1], 'A');
      await tester.ensureVisible(find.text('答题卡'));
      await tester.tap(find.text('答题卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '4'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField));
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '问题定位的合成答案');
      await tester.pump();
      expect(c.answers[4], '问题定位的合成答案');
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('下一题'));
      await tester.pumpAndSettle();
      expect(c.index, 4);
      await tester.tap(find.text('交卷').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('还有 2 道题未作答'), findsOneWidget);
      await tester.tap(find.text('继续检查'));
      await tester.pumpAndSettle();
      expect(api.submits, 0);
      await tester.tap(find.text('交卷').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认交卷'));
      await tester.pumpAndSettle();
      expect(find.text('交卷成功'), findsOneWidget);
      expect(find.text('成绩待评阅'), findsOneWidget);
      expect(api.submitted.first['content'], 'A');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
