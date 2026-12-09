import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../api/exam_api.dart';

/// 单题 AI 解析的读写入口，便于后台任务和测试替换实现。
abstract interface class ExamAnalysisGateway {
  Future<Map<String, dynamic>> analyze(Map<String, dynamic> question);

  Future<void> saveAnalysis(int questionId, String analysis);
}

class HttpExamAnalysisGateway implements ExamAnalysisGateway {
  const HttpExamAnalysisGateway();

  @override
  Future<Map<String, dynamic>> analyze(Map<String, dynamic> question) {
    final questionId = _asInt(question['questionId']);
    return aiAnalyzeExamQuestion(
      questionId: questionId,
      type: _asInt(question['type']),
      typeName: question['typeName']?.toString(),
      content: '${question['content'] ?? ''}',
      options: _analysisOptions(question),
      answer: '${question['answer'] ?? ''}',
      difficulty: _asInt(question['difficulty']),
      skillTag: question['skillTag']?.toString(),
    );
  }

  @override
  Future<void> saveAnalysis(int questionId, String analysis) =>
      fillExamQuestionAnalysis(questionId, analysis);

  static int _asInt(Object? value) =>
      value is int ? value : int.tryParse('$value') ?? 0;

  static List<String>? _analysisOptions(Map<String, dynamic> question) {
    final type = _asInt(question['type']);
    if (type > 3 && type != 6) return null;
    final raw = question['options'];
    if (raw is! List) return null;
    final options = raw
        .map((item) {
          if (item is Map) {
            final label = '${item['label'] ?? ''}'.trim();
            final text = '${item['text'] ?? item['value'] ?? ''}'.trim();
            return [label, text].where((part) => part.isNotEmpty).join('. ');
          }
          return '$item'.trim();
        })
        .where((item) => item.isNotEmpty)
        .toList();
    return options.isEmpty ? null : options;
  }
}

/// 题库批量解析后台任务。
///
/// 任务脱离页面生命周期运行，页面只监听进度；批量请求不会阻塞列表、
/// 题目详情或其他入口操作。连续失败 3 道时自动停止，避免持续请求。
class ExamAnalysisTaskController extends ChangeNotifier {
  ExamAnalysisTaskController({ExamAnalysisGateway? gateway})
    : _gateway = gateway ?? const HttpExamAnalysisGateway();

  static final ExamAnalysisTaskController instance =
      ExamAnalysisTaskController();

  final ExamAnalysisGateway _gateway;

  bool _running = false;
  int _total = 0;
  int _processed = 0;
  int _succeeded = 0;
  int _failed = 0;
  bool _stoppedEarly = false;
  int _finishRevision = 0;

  bool get isRunning => _running;
  int get total => _total;
  int get processed => _processed;
  int get succeeded => _succeeded;
  int get failed => _failed;
  bool get stoppedEarly => _stoppedEarly;

  /// 每完成一轮任务递增，页面用它判断是否需要刷新列表和提示结果。
  int get finishRevision => _finishRevision;

  /// 启动后台任务；已有任务运行或列表为空时返回 false。
  bool start(List<Map<String, dynamic>> questions) {
    if (_running || questions.isEmpty) return false;
    _running = true;
    _total = questions.length;
    _processed = 0;
    _succeeded = 0;
    _failed = 0;
    _stoppedEarly = false;
    notifyListeners();
    unawaited(_execute(List<Map<String, dynamic>>.of(questions)));
    return true;
  }

  Future<void> _execute(List<Map<String, dynamic>> questions) async {
    var continuousFailed = 0;
    for (final question in questions) {
      try {
        final questionId = question['questionId'] is int
            ? question['questionId'] as int
            : int.tryParse('${question['questionId']}') ?? 0;
        if (questionId <= 0) throw const FormatException('题目编号无效');
        final result = await _gateway.analyze(question);
        final analysis = '${result['analysis'] ?? ''}'.trim();
        if (analysis.isEmpty) throw const FormatException('未返回有效解析');
        await _gateway.saveAnalysis(questionId, analysis);
        _succeeded++;
        continuousFailed = 0;
      } catch (_) {
        _failed++;
        continuousFailed++;
      }
      _processed++;
      notifyListeners();
      if (continuousFailed >= 3) {
        _stoppedEarly = true;
        break;
      }
    }
    _running = false;
    _finishRevision++;
    notifyListeners();
  }
}
