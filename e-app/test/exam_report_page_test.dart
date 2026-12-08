import 'package:enterprise_recruiter/features/enterprise/exam/exam_report_page.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _report({int aiStatus = 2}) => {
  'recordId': 88,
  'candidateName': '强子',
  'positionTitle': '高级Java开发工程师',
  'paperName': 'Java 基础卷',
  'score': 35.0,
  'paperTotalScore': 51.0,
  'scoreRate': 68.6,
  'passThreshold': 35.7,
  'passStatus': 0,
  'aiStatus': aiStatus,
  'aiReport': aiStatus == 2
      ? {
          'score': 35.0,
          'paperTotalScore': 51.0,
          'scoreRate': 68.6,
          'passStatus': 0,
          'summary': '客观题表现稳定，主观题缺少边界与异常场景。',
          'strengths': ['HTTP 状态码等基础概念准确'],
          'weaknesses': ['登录测试未覆盖安全与异常场景'],
          'suggestions': ['按功能、边界、异常、安全四个维度补全用例'],
          'recommendation': '建议进入下一轮，并重点追问登录安全设计。',
          'questionComments': [
            {
              'questionId': 27,
              'questionNo': 3,
              'skillTag': '测试设计',
              'comment': '只覆盖了正确密码，缺少锁定、超时与注入场景。',
            },
          ],
        }
      : null,
};

void main() {
  testWidgets('笔试报告展示系统分数与 AI 分析', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ExamReportPage(
          recordId: 88,
          candidateName: '强子',
          loadReport: (_) async => _report(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('笔试评分报告'), findsOneWidget);
    expect(find.text('强子'), findsOneWidget);
    expect(find.text('未通过'), findsOneWidget);
    expect(find.text('总体评述'), findsOneWidget);
    expect(find.text('客观题表现稳定，主观题缺少边界与异常场景。'), findsOneWidget);
    expect(find.text('优势'), findsOneWidget);
    expect(find.text('薄弱点'), findsOneWidget);
    expect(find.text('改进建议'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('第 3 题'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('第 3 题'), findsOneWidget);
    expect(find.text('测试设计'), findsOneWidget);
  });

  testWidgets('未生成时可触发并展示返回的报告', (tester) async {
    var generated = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ExamReportPage(
          recordId: 88,
          candidateName: '强子',
          loadReport: (_) async => _report(aiStatus: generated ? 2 : 0),
          generateReport: (_) async {
            generated = true;
            return _report(aiStatus: 2);
          },
          pollInterval: const Duration(milliseconds: 10),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('尚未生成 AI 报告'), findsOneWidget);
    await tester.tap(find.text('生成 AI 报告'));
    await tester.pumpAndSettle();

    expect(generated, isTrue);
    expect(find.text('总体评述'), findsOneWidget);
    expect(find.text('客观题表现稳定，主观题缺少边界与异常场景。'), findsOneWidget);
  });

  testWidgets('生成中显示进度而不是空报告', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ExamReportPage(
          recordId: 88,
          candidateName: '强子',
          loadReport: (_) async => _report(aiStatus: 1),
          pollInterval: const Duration(seconds: 30),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('AI 正在阅读题目'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });
}
