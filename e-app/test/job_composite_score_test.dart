import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/data/job_detail_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/job_detail_page.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/job_score_weight_page.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/models/job_score_models.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/job_detail_fixture.dart';

Map<String, dynamic> _stage({
  required String key,
  required String name,
  required String category,
  required String categoryLabel,
  required int? stageId,
  double? score,
  double? rawScore,
  double? scoreMax,
  required double passScore,
  required String status,
  bool completed = true,
}) => {
  'key': key,
  'name': name,
  'category': category,
  'categoryLabel': categoryLabel,
  'stageId': stageId,
  'type': category == 'exam'
      ? 1
      : category == 'interview'
      ? 2
      : 0,
  'score': score,
  'rawScore': rawScore,
  'scoreMax': scoreMax,
  'passScore': passScore,
  'completed': completed,
  'passed': status == 'PASSED',
  'status': status,
};

Map<String, dynamic> _progressResult({
  bool eliminated = false,
  bool allPassed = false,
}) => {
  'resultId': 11,
  'aiScore': 82,
  'examRecordId': 88,
  'examScore': 88,
  'examPaperScore': 100,
  'scoreProgress': {
    'ai': _stage(
      key: 'ai',
      name: 'AI初筛',
      category: 'ai',
      categoryLabel: 'AI评分',
      stageId: null,
      score: 82,
      passScore: 30,
      status: 'PASSED',
    ),
    'rows': [
      _stage(
        key: 'ai',
        name: 'AI初筛',
        category: 'ai',
        categoryLabel: 'AI评分',
        stageId: null,
        score: 82,
        passScore: 30,
        status: 'PASSED',
      ),
      _stage(
        key: 'stage:11',
        name: '在线笔试（一）',
        category: 'exam',
        categoryLabel: '笔试',
        stageId: 11,
        score: 88,
        rawScore: 44,
        scoreMax: 50,
        passScore: 60,
        status: 'PASSED',
      ),
      _stage(
        key: 'stage:12',
        name: '在线笔试（二）',
        category: 'exam',
        categoryLabel: '笔试',
        stageId: 12,
        score: 84,
        passScore: 60,
        status: 'PASSED',
      ),
      _stage(
        key: 'stage:13',
        name: 'AI技术面试',
        category: 'interview',
        categoryLabel: '面试',
        stageId: 13,
        score: 89,
        passScore: 60,
        status: 'PASSED',
      ),
      _stage(
        key: 'stage:14',
        name: 'HR综合面试',
        category: 'interview',
        categoryLabel: '面试',
        stageId: 14,
        score: allPassed ? 88 : null,
        passScore: 60,
        status: allPassed ? 'PASSED' : 'PENDING',
        completed: allPassed,
      ),
    ],
    'stages': [
      _stage(
        key: 'stage:11',
        name: '在线笔试（一）',
        category: 'exam',
        categoryLabel: '笔试',
        stageId: 11,
        score: 88,
        rawScore: 44,
        scoreMax: 50,
        passScore: 60,
        status: 'PASSED',
      ),
      _stage(
        key: 'stage:12',
        name: '在线笔试（二）',
        category: 'exam',
        categoryLabel: '笔试',
        stageId: 12,
        score: 84,
        passScore: 60,
        status: 'PASSED',
      ),
      _stage(
        key: 'stage:13',
        name: 'AI技术面试',
        category: 'interview',
        categoryLabel: '面试',
        stageId: 13,
        score: 89,
        passScore: 60,
        status: 'PASSED',
      ),
      _stage(
        key: 'stage:14',
        name: 'HR综合面试',
        category: 'interview',
        categoryLabel: '面试',
        stageId: 14,
        score: allPassed ? 88 : null,
        passScore: 60,
        status: allPassed ? 'PASSED' : 'PENDING',
        completed: allPassed,
      ),
    ],
    'categories': [
      {
        'category': 'ai',
        'label': 'AI评分',
        'score': 82,
        'passScore': 30,
        'completed': 1,
        'total': 1,
        'passed': true,
      },
      {
        'category': 'exam',
        'label': '笔试',
        'score': 86,
        'passScore': 60,
        'completed': 2,
        'total': 2,
        'passed': true,
      },
      {
        'category': 'interview',
        'label': '面试',
        'score': 89,
        'passScore': 60,
        'completed': 1,
        'total': 2,
        'passed': true,
      },
    ],
    'latest': _stage(
      key: 'stage:13',
      name: 'AI技术面试',
      category: 'interview',
      categoryLabel: '面试',
      stageId: 13,
      score: 89,
      passScore: 60,
      status: 'PASSED',
    ),
    'active': _stage(
      key: 'stage:14',
      name: 'HR综合面试',
      category: 'interview',
      categoryLabel: '面试',
      stageId: 14,
      score: allPassed ? 88 : null,
      passScore: 60,
      status: allPassed ? 'PASSED' : 'PENDING',
      completed: allPassed,
    ),
    'eliminated': eliminated,
    'eliminatedStage': eliminated ? 'AI技术面试' : '',
    'passedCount': allPassed ? 5 : 4,
    'totalStages': 5,
    'currentScore': allPassed ? 88 : 89,
    'currentPassScore': 60,
    'currentStatus': 'PASSED',
    'currentStageName': allPassed ? 'HR综合面试' : 'AI技术面试',
  },
};

class _PassScoreSource extends JobDetailDataSource {
  int saves = 0;
  List<Map<String, Object?>> saved = [];

  @override
  Future<Map<String, dynamic>> loadScoreWeights(int id) async => {
    'items': [
      {
        'key': 'ai',
        'name': 'AI 初筛',
        'category': 'ai',
        'categoryLabel': 'AI 评分',
        'passScore': 30,
        'defaultPassScore': 30,
        'stageId': null,
      },
      {
        'key': 'stage:11',
        'name': '在线笔试（一）',
        'category': 'exam',
        'categoryLabel': '笔试',
        'passScore': 60,
        'defaultPassScore': 70,
        'stageId': 11,
      },
      {
        'key': 'stage:12',
        'name': '在线笔试（二）',
        'category': 'exam',
        'categoryLabel': '笔试',
        'passScore': 60,
        'defaultPassScore': 70,
        'stageId': 12,
      },
      {
        'key': 'stage:13',
        'name': 'AI技术面试',
        'category': 'interview',
        'categoryLabel': '面试',
        'passScore': 60,
        'defaultPassScore': 65,
        'stageId': 13,
      },
      {
        'key': 'stage:14',
        'name': 'HR综合面试',
        'category': 'interview',
        'categoryLabel': '面试',
        'passScore': 60,
        'defaultPassScore': 65,
        'stageId': 14,
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> saveScoreWeights(
    int id,
    List<Map<String, Object?>> items,
  ) async {
    saves++;
    saved = items;
    return {'items': items};
  }
}

class _LegacyPassScoreSource extends _PassScoreSource {
  @override
  Future<Map<String, dynamic>> loadScoreWeights(int id) async {
    final data = await super.loadScoreWeights(id);
    final items = (data['items'] as List)
        .map(
          (row) =>
              Map<String, dynamic>.from(row as Map)..remove('defaultPassScore'),
        )
        .toList();
    return {...data, 'items': items};
  }
}

class _OldWeightSource extends JobDetailDataSource {
  @override
  Future<Map<String, dynamic>> loadScoreWeights(int id) async =>
      throw const ApiException(
        "No static resource system/enterprise/jobs/1/score-weights",
      );
}

class _MissingTableSource extends JobDetailDataSource {
  @override
  Future<Map<String, dynamic>> loadScoreWeights(int id) async =>
      throw const ApiException(
        "Table 'recruit_agent.t_pos_score_weight' doesn't exist",
      );
}

void main() {
  test('阶段通过模型保留多轮次数、当前阶段分和独立通过分', () {
    final progress = JobStageProgress.fromCandidate(_progressResult());
    expect(progress.currentScore, 89);
    expect(progress.currentPassScore, 60);
    expect(progress.currentDisplayScore, 89);
    expect(progress.currentScoreMax, 100);
    expect(progress.rows[1].scoreLabel, '44/50');
    expect(progress.rows[2].scoreLabel, '84/100');
    expect(progress.rows.last.scoreLabel, '待评分');
    expect(progress.progressLabel, '4/5 阶段通过');
    expect(progress.categories[1].countLabel, '2次');
    expect(progress.categories[2].countLabel, '1/2次');
    expect(progress.rows.last.pending, isTrue);
    expect(progress.eliminated, isFalse);
  });

  test('笔试阶段行保留卷面原始分与满分，节点优先展示原始分', () {
    final row = JobStageScoreRow.fromJson({
      'key': 'stage:11',
      'name': '在线笔试（一）',
      'category': 'exam',
      'categoryLabel': '笔试',
      'stageId': 11,
      'score': 88,
      'rawScore': 44,
      'scoreMax': 50,
      'passScore': 60,
      'status': 'PASSED',
    });
    expect(row.score, 88);
    expect(row.rawScore, 44);
    expect(row.scoreMax, 50);
    expect(row.displayScore, 44);
  });

  testWidgets('求职者卡片展示当前阶段得分、通过状态与阶段节点', (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobDetailPage(
          job: const {'posId': 1},
          initialTab: 1,
          source: DetailFakeSource(scoreResult: [_progressResult()]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('job-candidate-11'));
    expect(
      find.descendant(of: card, matching: find.text('89.0')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.byKey(const ValueKey('job-candidate-exam-score-11')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('查看评分报告')),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.text('4/5 阶段通过')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.byKey(const ValueKey('job-score-panel-11')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.text('阶段通过情况')),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.text('各阶段独立判定，达到通过比例进入下一阶段')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('job-composite-ring-11')));
    await tester.pumpAndSettle();
    expect(find.text('阶段通过情况'), findsWidgets);
    expect(find.text('89.0/100'), findsOneWidget);
    expect(find.text('AI初筛'), findsWidgets);
    expect(find.text('82/100'), findsOneWidget);
    expect(find.text('44/50'), findsOneWidget);
    expect(find.text('84/100'), findsOneWidget);
    expect(find.text('89/100'), findsOneWidget);
    expect(find.text('待评分'), findsWidgets);
    expect(
      find.text('这里展示的是通过比例；笔试通过分按试卷总分 × 比例折算，达到后进入下一阶段，未达到自动淘汰。'),
      findsNothing,
    );
    expect(find.text('HR综合面试'), findsWidgets);
    await tester.tap(find.byKey(const Key('score-breakdown-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets('已淘汰候选人主按钮置灰并显示已淘汰', (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobDetailPage(
          job: const {'posId': 1},
          initialTab: 1,
          source: DetailFakeSource(
            scoreResult: [_progressResult(eliminated: true)],
          ),
          candidateBuilder: (candidate) =>
              Scaffold(body: Text('合成详情 ${candidate['talId']}')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final button = find.byKey(const ValueKey('job-candidate-11-invite'));
    expect(button, findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(
      find.descendant(of: button, matching: find.text('已淘汰')),
      findsOneWidget,
    );
    final terminalHint = find.byKey(
      const ValueKey('job-candidate-11-terminal-hint'),
    );
    expect(terminalHint, findsOneWidget);
    await tester.tap(terminalHint);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('job-candidate-11-terminal-dialog')),
      findsOneWidget,
    );
    expect(find.text('求职者已淘汰'), findsOneWidget);
    expect(find.text('该求职者已被淘汰，无法继续推进招聘流程。'), findsOneWidget);
    expect(find.text('合成详情 11'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('job-candidate-11-terminal-ok')),
    );
    await tester.pumpAndSettle();
    expect(find.text('求职者已淘汰'), findsNothing);
    final card = find.byKey(const ValueKey('job-candidate-11'));
    expect(
      find.descendant(
        of: card,
        matching: find.byKey(const ValueKey('job-stage-status-11')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.text('已淘汰')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(
        of: card,
        matching: find.byKey(const ValueKey('job-candidate-11-more')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.byIcon(Icons.keyboard_arrow_down),
      ),
      findsNothing,
    );
  });

  testWidgets('全部阶段通过时主按钮变绿并显示录用', (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobDetailPage(
          job: const {'posId': 1},
          initialTab: 1,
          source: DetailFakeSource(
            scoreResult: [_progressResult(allPassed: true)],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final button = find.byKey(const ValueKey('job-candidate-11-invite'));
    expect(button, findsOneWidget);
    expect(
      find.descendant(of: button, matching: find.text('录用')),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    final group = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('job-candidate-11-invite-group')),
    );
    expect((group.decoration as BoxDecoration).color, AppColors.success);
    expect(find.byKey(const ValueKey('job-candidate-11-more')), findsNothing);
  });

  testWidgets('阶段成绩卡在320dp双倍字号下不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: JobDetailPage(
          job: const {'posId': 1},
          initialTab: 1,
          source: DetailFakeSource(scoreResult: [_progressResult()]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('job-score-panel-11')), findsNothing);
    expect(find.byKey(const ValueKey('job-composite-ring-11')), findsOneWidget);
  });

  testWidgets('通过分页按阶段分组，恢复企业默认比例后保存', (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = _PassScoreSource();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobScoreWeightPage(positionId: 1, source: source),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('通过分设置'), findsOneWidget);
    expect(find.text('各阶段独立通过比例'), findsOneWidget);
    expect(find.text('当前流程共 5 个判定项，均按百分比判定'), findsOneWidget);
    expect(find.text('AI 初筛'), findsOneWidget);
    expect(find.text('HR综合面试'), findsOneWidget);
    expect(find.text('60%'), findsWidgets);
    final thresholdSlider = tester.widget<Slider>(
      find.byKey(const ValueKey('score-weight-slider-stage:14')),
    );
    expect(thresholdSlider.min, 0);
    expect(thresholdSlider.max, 100);

    tester
        .widget<Slider>(
          find.byKey(const ValueKey('score-weight-slider-stage:14')),
        )
        .onChanged!(80);
    await tester.pump();
    expect(find.text('80%'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('score-weight-save')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('score-weight-default')));
    await tester.pump();
    expect(find.text('65%'), findsNWidgets(2));
    expect(find.text('70%'), findsNWidgets(2));
    expect(find.text('60%'), findsNothing);
    await tester.tap(find.byKey(const Key('score-weight-save')));
    await tester.pumpAndSettle();
    expect(source.saves, 1);
    expect(source.saved.length, 5);
    expect(
      source.saved.firstWhere((item) => item['key'] == 'stage:14')['passScore'],
      65,
    );
  });

  testWidgets('旧后端缺少默认字段时恢复默认保持当前比例', (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobScoreWeightPage(
          positionId: 1,
          source: _LegacyPassScoreSource(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('60%'), findsWidgets);

    await tester.tap(find.byKey(const Key('score-weight-default')));
    await tester.pump();
    expect(find.text('60%'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('旧后端缺少通过分接口时给出可执行的版本提示', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobScoreWeightPage(positionId: 1, source: _OldWeightSource()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('通过分加载失败'), findsOneWidget);
    expect(find.text('服务器尚未部署阶段通过分接口，请先更新后端'), findsOneWidget);
    expect(find.textContaining('No static resource'), findsNothing);
  });

  testWidgets('数据库未迁移时提示先执行迁移脚本', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobScoreWeightPage(positionId: 1, source: _MissingTableSource()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('数据库尚未执行阶段通过分配置迁移，请先执行迁移脚本'), findsOneWidget);
    expect(find.textContaining("doesn't exist"), findsNothing);
  });
}
