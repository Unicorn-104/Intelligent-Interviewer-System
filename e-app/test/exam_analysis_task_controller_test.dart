import 'dart:async';

import 'package:enterprise_recruiter/features/enterprise/exam/exam_analysis_task_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGateway implements ExamAnalysisGateway {
  _FakeGateway({this.failingIds = const <int>{}});

  final Set<int> failingIds;
  final Map<int, Completer<Map<String, dynamic>>> pending = {};
  final Map<int, int> saveCounts = {};

  @override
  Future<Map<String, dynamic>> analyze(Map<String, dynamic> question) {
    final id = question['questionId'] as int;
    if (failingIds.contains(id)) {
      return Future<Map<String, dynamic>>.error(StateError('analyze failed'));
    }
    return (pending[id] ??= Completer<Map<String, dynamic>>()).future;
  }

  @override
  Future<void> saveAnalysis(int questionId, String analysis) async {
    saveCounts[questionId] = (saveCounts[questionId] ?? 0) + 1;
  }

  void complete(int questionId) {
    pending[questionId]!.complete(<String, dynamic>{'analysis': '解析结果'});
  }
}

Future<void> _flushEvents() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

List<Map<String, dynamic>> _questions(int count) => [
  for (var i = 1; i <= count; i++)
    <String, dynamic>{'questionId': i, 'content': '题目 $i'},
];

void main() {
  test('批量解析在后台逐题推进，启动不会等待请求完成', () async {
    final gateway = _FakeGateway();
    final controller = ExamAnalysisTaskController(gateway: gateway);

    expect(controller.start(_questions(2)), isTrue);
    expect(controller.isRunning, isTrue);
    expect(controller.total, 2);
    expect(controller.processed, 0);
    expect(controller.start(_questions(2)), isFalse);

    gateway.complete(1);
    await _flushEvents();
    expect(controller.isRunning, isTrue);
    expect(controller.processed, 1);
    expect(controller.succeeded, 1);

    gateway.complete(2);
    await _flushEvents();
    expect(controller.isRunning, isFalse);
    expect(controller.processed, 2);
    expect(controller.succeeded, 2);
    expect(controller.finishRevision, 1);
    expect(gateway.saveCounts, {1: 1, 2: 1});
  });

  test('连续失败 3 道后自动停止并结束任务', () async {
    final gateway = _FakeGateway(failingIds: {1, 2, 3, 4, 5});
    final controller = ExamAnalysisTaskController(gateway: gateway);

    expect(controller.start(_questions(5)), isTrue);
    await _flushEvents();

    expect(controller.isRunning, isFalse);
    expect(controller.processed, 3);
    expect(controller.failed, 3);
    expect(controller.stoppedEarly, isTrue);
    expect(controller.finishRevision, 1);
  });

  test('空列表不会启动任务', () {
    final controller = ExamAnalysisTaskController(gateway: _FakeGateway());
    expect(controller.start(const []), isFalse);
    expect(controller.isRunning, isFalse);
  });
}
