import 'package:enterprise_recruiter/features/enterprise/review/data/review_data_source.dart';
import 'package:enterprise_recruiter/features/enterprise/review/evaluation_report_page.dart';
import 'package:enterprise_recruiter/features/enterprise/review/review_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeReviewDataSource extends ReviewDataSource {
  FakeReviewDataSource({this.rows = const [], Map<String, dynamic>? detail})
    : detailData =
          detail ??
          const {
            'dimensionScores': <String, dynamic>{},
            'transcript': <Map<String, dynamic>>[],
            'reportStatus': 2,
          };

  List<Map<String, dynamic>> rows;
  Map<String, dynamic> detailData;

  int listCalls = 0;
  int retryCalls = 0;
  int cascadeCalls = 0;
  String? lastState;
  bool? lastConfirmFinal;
  Map<String, double>? lastAdjustedScores;
  String? lastRejectReason;

  @override
  Future<List<Map<String, dynamic>>> list({
    required String state,
    int pageNum = 1,
    int pageSize = 20,
  }) async {
    listCalls++;
    lastState = state;
    return rows;
  }

  @override
  Future<Map<String, dynamic>> detail(int sessionId) async => detailData;

  @override
  Future<Map<String, dynamic>> retryReport(int sessionId) async {
    retryCalls++;
    return {'reportStatus': 'generating'};
  }

  @override
  Future<Map<String, dynamic>> confirm(
    int sessionId, {
    bool? isFinal,
    int? recommendation,
    String? comment,
  }) async {
    lastConfirmFinal = isFinal;
    return {'message': '已确认通过'};
  }

  @override
  Future<Map<String, dynamic>> adjust(
    int sessionId,
    Map<String, double> scores, {
    bool? isFinal,
    int? recommendation,
    String? comment,
  }) async {
    lastAdjustedScores = scores;
    return {'message': '评分已调整并确认通过'};
  }

  @override
  Future<Map<String, dynamic>> reject(int sessionId, {String? reason}) async {
    lastRejectReason = reason;
    return {'message': '已驳回'};
  }

  @override
  Future<Map<String, dynamic>> cascade(int sessionId) async {
    cascadeCalls++;
    return {'message': '已创建下一轮预约'};
  }
}

Map<String, dynamic> reviewRow({
  int reportStatus = 2,
  Object? overallScore = 82.5,
  int round = 2,
  int totalRounds = 2,
  int hrStatus = 0,
  int? hrRecommendation,
  String? reportError,
}) => {
  'sessionId': 101,
  'candidateName': '张伟',
  'positionTitle': '前端开发工程师',
  'round': round,
  'totalRounds': totalRounds,
  'reportStatus': reportStatus,
  'reportError': reportError,
  'overallScore': overallScore,
  'hrStatus': hrStatus,
  'hrRecommendation': hrRecommendation,
  'candidateAvatar': null,
};

void main() {
  Widget wrap(Widget child) => MaterialApp(theme: AppTheme.light, home: child);

  testWidgets('终审列表展示真实报告分数与终面标记', (tester) async {
    final fake = FakeReviewDataSource(rows: [reviewRow()]);
    await tester.pumpWidget(wrap(ReviewPage(dataSource: fake)));
    await tester.pumpAndSettle();

    expect(fake.lastState, 'pending');
    expect(find.text('张伟'), findsOneWidget);
    expect(find.text('前端开发工程师'), findsOneWidget);
    expect(find.text('终面 · 第2轮'), findsOneWidget);
    expect(find.textContaining('82.5'), findsWidgets);
    expect(find.widgetWithText(FilledButton, '通过'), findsOneWidget);
  });

  testWidgets('报告失败时展示原因并可重新生成', (tester) async {
    final fake = FakeReviewDataSource(
      rows: [
        reviewRow(
          reportStatus: 3,
          overallScore: null,
          reportError: 'AUDIO_EMPTY',
        ),
      ],
    );
    await tester.pumpWidget(wrap(ReviewPage(dataSource: fake)));
    await tester.pumpAndSettle();

    expect(find.textContaining('录像中没有有效声音'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '通过'), findsNothing);

    await tester.tap(find.text('生成报告'));
    await tester.pumpAndSettle();
    expect(fake.retryCalls, 1);
  });

  testWidgets('终面确认把 isFinal=true 传给后端', (tester) async {
    final fake = FakeReviewDataSource(rows: [reviewRow()]);
    await tester.pumpWidget(wrap(ReviewPage(dataSource: fake)));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '通过'));
    await tester.pumpAndSettle();
    expect(find.textContaining('待发 Offer'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '确认通过'));
    await tester.pumpAndSettle();

    expect(fake.lastConfirmFinal, isTrue);
  });

  testWidgets('调整评分后非终面继续触发级联', (tester) async {
    final fake = FakeReviewDataSource(
      rows: [reviewRow(round: 1, totalRounds: 2)],
      detail: {
        'reportStatus': 2,
        'overallScore': 82.5,
        'dimensionScores': {
          '1': {'score': 80, 'evidence': <String>[]},
          '2': {'score': 78, 'evidence': <String>[]},
          '3': {'score': 76, 'evidence': <String>[]},
          '4': {'score': 82, 'evidence': <String>[]},
          '5': {'score': 85, 'evidence': <String>[]},
        },
        'transcript': <Map<String, dynamic>>[],
      },
    );
    await tester.pumpWidget(wrap(ReviewPage(dataSource: fake)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('调整评分'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存并确认'));
    await tester.pumpAndSettle();

    expect(fake.lastAdjustedScores?['1'], 80);
    expect(fake.cascadeCalls, 1);
  });

  testWidgets('报告页展示五维评分、总结和逐字稿入口', (tester) async {
    final fake = FakeReviewDataSource(
      detail: {
        'reportStatus': 2,
        'overallScore': 82.5,
        'dimensionScores': {
          '1': {
            'score': 88,
            'evidence': ['我负责过招聘系统前端开发'],
          },
          '2': {
            'score': 80,
            'evidence': ['我使用 Vue 和 React 完成过多个项目'],
          },
          '3': {'score': 76, 'evidence': <String>[]},
          '4': {'score': 82, 'evidence': <String>[]},
          '5': {'score': 86, 'evidence': <String>[]},
        },
        'summary': '候选人具备真实前端项目经验，表达清晰。',
        'advantages': '有真实项目经验\n熟悉 React',
        'risks': '大型团队经验需要继续验证',
        'gaps': '缺少复杂性能优化案例',
        'recommendation': '建议进入下一轮，重点验证工程化深度。',
        'transcript': [
          {'role': 3, 'content': '我负责过招聘系统前端开发', 'intent': 'asr_recording'},
          {
            'role': 3,
            'content': '我使用 Vue 和 React 完成过多个项目',
            'intent': 'asr_recording',
          },
        ],
      },
    );
    await tester.pumpWidget(
      wrap(EvaluationReportPage(review: reviewRow(), dataSource: fake)),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI 综合评估'), findsOneWidget);
    expect(find.text('专业能力'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('候选人具备真实前端项目经验'),
      300,
    );
    expect(find.textContaining('候选人具备真实前端项目经验'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('逐字稿 2 条'), 300);
    expect(find.text('逐字稿 2 条'), findsOneWidget);

    await tester.tap(find.text('逐字稿 2 条'));
    await tester.pumpAndSettle();
    expect(find.text('面试逐字稿'), findsOneWidget);
    expect(find.text('录音转写'), findsNWidgets(2));
    expect(find.textContaining('未区分说话人'), findsOneWidget);
  });
}
