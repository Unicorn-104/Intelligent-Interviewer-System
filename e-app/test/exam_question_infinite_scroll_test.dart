import 'dart:math' as math;

import 'package:enterprise_recruiter/api/exam_api.dart';
import 'package:enterprise_recruiter/features/enterprise/exam/exam_management_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('题库滚动到底部自动加载下一页，不显示已加载和加载更多', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final calls = <Map<String, Object?>>[];
    Future<ExamQuestionPage> loadQuestionPage(
      Map<String, Object?> query,
    ) async {
      calls.add(query);
      final pageNum = query['pageNum']! as int;
      final pageSize = query['pageSize']! as int;
      final start = (pageNum - 1) * pageSize;
      final count = math.min(pageSize, 120 - start);
      return ExamQuestionPage(
        rows: List.generate(
          count,
          (index) => {
            'questionId': start + index + 1,
            'companyId': null,
            'content': '分页题目 ${start + index + 1}',
            'type': 1,
            'score': 5,
            'difficulty': 2,
          },
        ),
        total: 120,
        missingAnalysis: 5,
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        home: ExamManagementPage(
          loadQuestionPage: loadQuestionPage,
          loadPapers: () async => const [],
          loadJobs: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(calls.length, 1);
    expect(calls.single['pageNum'], 1);
    expect(calls.single['pageSize'], 50);
    expect(find.textContaining('已加载'), findsNothing);
    expect(find.text('加载更多'), findsNothing);
    expect(find.byKey(const ValueKey('exam-load-more')), findsNothing);

    await tester.drag(
      find.byKey(const ValueKey('exam-question-list')),
      const Offset(0, -100000),
    );
    await tester.pumpAndSettle();

    expect(calls.length, 2);
    expect(calls.last['pageNum'], 2);
    expect(calls.last['pageSize'], 50);
    expect(find.textContaining('已加载'), findsNothing);

    await tester.drag(
      find.byKey(const ValueKey('exam-question-list')),
      const Offset(0, -100000),
    );
    await tester.pumpAndSettle();

    expect(calls.length, 3);
    expect(calls.last['pageNum'], 3);
    expect(calls.last['pageSize'], 50);
    expect(find.byKey(const ValueKey('exam-loading-more')), findsNothing);
  });
}
