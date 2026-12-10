import 'package:enterprise_recruiter/core/network/api_exception.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/data/job_detail_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/job_detail_page.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/job_score_weight_page.dart';
import 'package:enterprise_recruiter/features/enterprise/jobs/models/job_score_models.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/job_detail_fixture.dart';

Map<String, dynamic> _scoreResult() => {
  'resultId': 11,
  'aiScore': 82,
  'finalScore': 85.1,
  'scoreCompletedParts': 4,
  'scoreTotalParts': 5,
  'completedWeight': 70,
  'weightedScore': 59.6,
  'scoreSummary': [
    {
      'category': 'ai',
      'label': 'AI 评分',
      'score': 82,
      'completed': 1,
      'total': 1,
    },
    {
      'category': 'exam',
      'label': '笔试',
      'score': 86,
      'completed': 2,
      'total': 2,
    },
    {
      'category': 'interview',
      'label': '面试',
      'score': 89,
      'completed': 1,
      'total': 2,
    },
  ],
  'scoreBreakdown': [
    {
      'key': 'ai',
      'name': 'AI 初筛',
      'categoryLabel': 'AI',
      'weight': 30,
      'score': 82,
      'weighted': 24.6,
      'completed': true,
    },
    {
      'key': 'stage:11',
      'name': '在线笔试（一）',
      'categoryLabel': '笔试',
      'weight': 10,
      'score': 88,
      'weighted': 8.8,
      'completed': true,
    },
    {
      'key': 'stage:12',
      'name': '在线笔试（二）',
      'categoryLabel': '笔试',
      'weight': 10,
      'score': 84,
      'weighted': 8.4,
      'completed': true,
    },
    {
      'key': 'stage:13',
      'name': 'AI技术面试',
      'categoryLabel': '面试',
      'weight': 20,
      'score': 89,
      'weighted': 17.8,
      'completed': true,
    },
    {
      'key': 'stage:14',
      'name': 'HR综合面试',
      'categoryLabel': '面试',
      'weight': 30,
      'completed': false,
    },
  ],
};

class _WeightSource extends JobDetailDataSource {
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
        'weight': 30,
        'stageId': null,
      },
      {
        'key': 'stage:11',
        'name': '在线笔试（一）',
        'category': 'exam',
        'categoryLabel': '笔试',
        'weight': 10,
        'stageId': 11,
      },
      {
        'key': 'stage:12',
        'name': '在线笔试（二）',
        'category': 'exam',
        'categoryLabel': '笔试',
        'weight': 10,
        'stageId': 12,
      },
      {
        'key': 'stage:13',
        'name': 'AI技术面试',
        'category': 'interview',
        'categoryLabel': '面试',
        'weight': 20,
        'stageId': 13,
      },
      {
        'key': 'stage:14',
        'name': 'HR综合面试',
        'category': 'interview',
        'categoryLabel': '面试',
        'weight': 30,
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
  test('多轮阶段综合分模型保留完成进度与分类次数', () {
    final score = JobCompositeScore.fromCandidate(_scoreResult());
    expect(score.finalScore, 85.1);
    expect(score.progressLabel, '4/5 项');
    expect(score.formulaLabel, '59.6 ÷ 70% = 85.1');
    expect(score.categories[1].countLabel, '2次');
    expect(score.categories[2].countLabel, '1/2次');
    expect(score.breakdown.last.completed, isFalse);
  });

  testWidgets('求职者卡片展示综合分、多轮次数与成绩明细', (tester) async {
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
          source: DetailFakeSource(scoreResult: [_scoreResult()]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('job-candidate-11'));
    expect(
      find.descendant(of: card, matching: find.text('85.1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('4/5 项')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('86')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('2次')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('1/2次')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('job-score-panel-11')));
    await tester.pumpAndSettle();
    expect(find.text('成绩构成'), findsWidgets);
    expect(find.text('59.6 ÷ 70% = 85.1'), findsOneWidget);
    expect(find.text('HR综合面试'), findsWidgets);
    expect(find.text('待完成'), findsOneWidget);
    await tester.tap(find.byKey(const Key('score-breakdown-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets('多阶段成绩卡在320dp双倍字号下不溢出', (tester) async {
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
          source: DetailFakeSource(scoreResult: [_scoreResult()]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('job-score-panel-11')), findsOneWidget);
  });

  testWidgets('权重页按阶段分组，合计不为100时禁止保存', (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = _WeightSource();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobScoreWeightPage(positionId: 1, source: source),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('合计 100%'), findsOneWidget);
    expect(find.text('2 个阶段'), findsWidgets);
    expect(find.text('AI 初筛'), findsOneWidget);
    expect(find.text('HR综合面试'), findsOneWidget);

    tester
        .widget<Slider>(
          find.byKey(const ValueKey('score-weight-slider-stage:14')),
        )
        .onChanged!(10);
    await tester.pump();
    expect(find.text('合计 80%'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('score-weight-save')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const Key('score-weight-default')));
    await tester.pump();
    expect(find.text('合计 100%'), findsOneWidget);
    await tester.tap(find.byKey(const Key('score-weight-save')));
    await tester.pumpAndSettle();
    expect(source.saves, 1);
    expect(source.saved.length, 5);
    expect(
      source.saved.firstWhere((item) => item['key'] == 'stage:14')['weight'],
      30,
    );
  });

  testWidgets('旧后端缺少权重接口时给出可执行的版本提示', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JobScoreWeightPage(positionId: 1, source: _OldWeightSource()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('权重加载失败'), findsOneWidget);
    expect(find.text('服务器尚未部署综合分权重接口，请先更新后端'), findsOneWidget);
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
    expect(find.text('数据库尚未执行综合分权重迁移，请先执行迁移脚本'), findsOneWidget);
    expect(find.textContaining("doesn't exist"), findsNothing);
  });
}
