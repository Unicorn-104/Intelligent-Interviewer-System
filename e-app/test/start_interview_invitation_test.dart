import 'package:enterprise_recruiter/features/enterprise/dashboard/home_models.dart';
import 'package:enterprise_recruiter/features/enterprise/interview/start_interview_invitation.dart';
import 'package:enterprise_recruiter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> interviewRow({bool withoutAppointment = false}) => {
  if (!withoutAppointment) 'appointmentId': 7,
  'positionId': 100,
  'candidateId': 200,
  'candidateName': '若依',
  'positionTitle': '示例岗位',
  'stageId': 31,
  'stageType': 2,
  'stageName': 'AI技术面试',
  'interviewerId': 9,
  'candidateUserId': 12,
  'startTime': '2026-10-28 20:00',
  'endTime': '2026-10-28 20:30',
  'status': 1,
  if (!withoutAppointment) 'sessionId': 88,
};

HomeInterview interview(Map<String, dynamic> raw) => HomeInterview(
  raw: raw,
  startTime: DateTime.utc(2026, 10, 28, 12),
  status: 1,
);

class EntryHarness {
  EntryHarness({this.failure, this.result = const {'sessionId': 88}});
  final Object? failure;
  final Map<String, dynamic> result;
  final calls = <int>[];

  Future<Map<String, dynamic>> enter(int appointmentId) async {
    calls.add(appointmentId);
    if (failure != null) throw failure!;
    return result;
  }
}

Future<void> mountDirect(
  WidgetTester tester,
  EntryHarness harness, {
  Map<String, dynamic>? raw,
}) async {
  tester.view.physicalSize = const Size(430, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => startInterviewDirect(
                context,
                interview(raw ?? interviewRow()),
                enter: harness.enter,
                roomBuilder: (session) =>
                    Scaffold(body: Text('会议-${session["sessionId"]}')),
              ),
              child: const Text('开始面试'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('开始面试'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('开始面试直接请求预约场次并打开会议室', (tester) async {
    final harness = EntryHarness();
    await mountDirect(tester, harness);
    expect(harness.calls, [7]);
    expect(find.text('会议-88'), findsOneWidget);
    expect(find.textContaining('conference-join'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('直接入会失败时提示且不打开会议室', (tester) async {
    final harness = EntryHarness(failure: '面试开始前 5 分钟才能进入');
    await mountDirect(tester, harness);
    expect(harness.calls, [7]);
    expect(find.textContaining('进入面试失败'), findsOneWidget);
    expect(find.textContaining('会议-'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('预约信息不完整时不请求接口', (tester) async {
    final harness = EntryHarness();
    await mountDirect(tester, harness, raw: interviewRow(withoutAppointment: true));
    expect(harness.calls, isEmpty);
    expect(find.text('面试信息不完整，无法进入会议'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('后端未返回场次时提示稍后重试', (tester) async {
    final harness = EntryHarness(result: <String, dynamic>{'sessionId': null});
    await mountDirect(tester, harness);
    expect(harness.calls, [7]);
    expect(find.text('面试场次尚未准备好，请稍后重试'), findsOneWidget);
    expect(find.textContaining('会议-'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
