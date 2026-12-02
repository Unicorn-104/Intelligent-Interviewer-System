import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_exception.dart';
import '../data/exam_api.dart';
import '../data/exam_draft_store.dart';
import '../domain/exam_question.dart';

enum ExamPhase {
  loading,
  preparation,
  awaitingQuestions,
  answering,
  blocked,
  finished,
  error,
}

class ExamController extends ChangeNotifier {
  ExamController({
    required this.api,
    required this.scheduleId,
    required this.drafts,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  final ExamApi api;
  final int scheduleId;
  final ExamDraftStore drafts;
  final DateTime Function() now;
  ExamPhase phase = ExamPhase.loading;
  Map<String, dynamic> entry = {}, result = {};
  List<ExamQuestion> questions = [];
  final Map<int, String> answers = {};
  final Map<int, String> _syncedAnswers = {};
  int? recordId;
  int index = 0, _revision = 0, _savedRevision = 0;
  bool busy = false, saving = false, uncertain = false, _disposed = false;
  String? error, storageError;
  DateTime? _deadline;
  Timer? _timer, _debounce, _draftDebounce;
  Future<void>? _saving;
  Future<void> _storageQueue = Future.value();
  bool _expiryHandled = false;
  DateTime? _nextAutosave;

  Map<String, dynamic> get submitRule {
    Object? rule = entry['submitRule'];
    if (rule is String) {
      try {
        rule = jsonDecode(rule);
      } catch (_) {
        return {};
      }
    }
    return rule is Map ? Map<String, dynamic>.from(rule) : {};
  }

  int get autosaveInterval =>
      examInt(submitRule['autosaveInterval'], 30).clamp(1, 300);
  bool get allowEarlySubmit =>
      ![false, 0, 'false', '0'].contains(submitRule['allowEarly']);
  bool get canSubmit => editable && allowEarlySubmit;

  int get remainingSec => _deadline == null
      ? 0
      : ((_deadline!.difference(now()).inMilliseconds + 999) ~/ 1000).clamp(
          0,
          864000,
        );
  bool get dirty => _revision != _savedRevision;
  bool get editable =>
      phase == ExamPhase.answering && !busy && !uncertain && remainingSec > 0;
  int get answeredCount =>
      questions.where((q) => (answers[q.id] ?? '').trim().isNotEmpty).length;
  String get title =>
      (result['paperName'] ?? entry['paperName'] ?? '在线笔试').toString();
  void changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() => enter(start: false);

  Future<void> enter({bool start = true}) async {
    if (busy || phase == ExamPhase.answering) return;
    busy = true;
    error = null;
    phase = ExamPhase.loading;
    changed();
    try {
      entry = await api.entry(scheduleId);
      if (_disposed) return;
      final recordStatus = examInt(entry['recordStatus']);
      if (examInt(entry['scheduleId'], scheduleId) != scheduleId) {
        throw const ApiException('试卷信息不完整，请联系招聘者');
      }
      if (examInt(entry['status']) == 3 || recordStatus == 3) {
        phase = ExamPhase.blocked;
        error = recordStatus == 3 ? '本次笔试已作废，请联系招聘者' : '本次笔试已取消';
      } else if (entry['recordId'] == null && entry['openNow'] != true) {
        phase = ExamPhase.blocked;
        final start = DateTime.tryParse(
          entry['startAt'].toString().replaceFirst(' ', 'T'),
        );
        final end = DateTime.tryParse(
          entry['endAt'].toString().replaceFirst(' ', 'T'),
        );
        error = start != null && now().isBefore(start)
            ? '笔试尚未开始，请在开放时间进入'
            : end != null && now().isAfter(end)
            ? '本次笔试已截止'
            : '当前未开放作答，请按开放时间进入或联系招聘者';
      } else if (!start) {
        phase = ExamPhase.preparation;
      } else {
        // This is the sole automatic start request for this screen instance.
        await _start();
      }
    } catch (e) {
      if (!_disposed) {
        phase = ExamPhase.error;
        error = _message(e, '暂时无法进入笔试，请稍后重试或联系招聘者');
      }
    } finally {
      busy = false;
      changed();
    }
  }

  Future<void> _start() async {
    final watch = Stopwatch()..start();
    final data = await api.start(scheduleId);
    if (_disposed) return;
    if (await _finish(data)) return;
    final raw = data['questions'];
    final id = examInt(data['recordId']);
    if (id <= 0 || examInt(data['status']) != 1 || raw is! List) {
      throw const ApiException('试卷信息不完整，请联系招聘者');
    }
    if (raw.isEmpty) {
      recordId = id;
      result = data;
      phase = ExamPhase.awaitingQuestions;
      error = '未获取到本场试题，请联系招聘者确认试卷。你也可以重新进入获取，原考试计时继续。';
      return;
    }
    final parsed = raw
        .map((q) => ExamQuestion.fromJson(Map<String, dynamic>.from(q as Map)))
        .toList();
    if (parsed.map((q) => q.id).toSet().length != parsed.length) {
      throw const FormatException('duplicate questions');
    }
    recordId = id;
    questions = parsed;
    answers.clear();
    answers.addAll({for (final q in parsed) q.id: q.answer});
    _syncedAnswers.clear();
    _syncedAnswers.addAll(answers);
    try {
      final local = await drafts.read(id);
      if (_disposed) return;
      for (final q in parsed) {
        if (local.containsKey(q.id)) answers[q.id] = local[q.id]!;
      }
      _revision = 0;
      _savedRevision = 0;
      if (parsed.any((q) => answers[q.id] != q.answer)) _revision++;
    } catch (_) {
      storageError = '本机答案备份暂不可用，请保持页面打开';
    }
    if (_disposed) return;
    _setRemaining(data, watch.elapsed);
    result = data;
    phase = ExamPhase.answering;
    uncertain = false;
    _nextAutosave = now().add(Duration(seconds: autosaveInterval));
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (phase != ExamPhase.answering || _disposed) return;
      changed();
      if (remainingSec == 0 && !_expiryHandled) {
        _expiryHandled = true;
        unawaited(save(force: true));
      } else if (remainingSec > 0 &&
          dirty &&
          !saving &&
          !busy &&
          !uncertain &&
          _nextAutosave != null &&
          !now().isBefore(_nextAutosave!)) {
        _nextAutosave = now().add(Duration(seconds: autosaveInterval));
        unawaited(save());
      }
    });
  }

  void setAnswer(int id, String value) {
    if (!editable ||
        !questions.any((q) => q.id == id) ||
        answers[id] == value) {
      return;
    }
    answers[id] = value;
    _revision++;
    error = null;
    changed();
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_backup());
    });
  }

  void selectQuestion(int value) {
    if (value < 0 || value >= questions.length) return;
    index = value;
    changed();
  }

  List<Map<String, dynamic>> _payload() => [
    for (final q in questions)
      {'questionId': q.id, 'content': answers[q.id] ?? ''},
  ];

  Future<void> _backup() {
    final id = recordId;
    if (id == null) return Future.value();
    final snapshot = <int, String>{
      for (final answer in answers.entries)
        if (answer.value != _syncedAnswers[answer.key])
          answer.key: answer.value,
    };
    _storageQueue = _storageQueue
        .then((_) => drafts.write(id, snapshot))
        .catchError((Object _) {
          storageError = '本机答案备份暂不可用，请保持页面打开';
          changed();
        });
    return _storageQueue;
  }

  Future<void> save({bool force = false}) async {
    while (_saving != null) {
      await _saving;
      if (_disposed) return;
    }
    if (_disposed ||
        recordId == null ||
        phase != ExamPhase.answering ||
        busy ||
        uncertain ||
        (!force && !dirty)) {
      return;
    }
    final operation = _save();
    _saving = operation;
    try {
      await operation;
    } finally {
      if (identical(_saving, operation)) _saving = null;
    }
  }

  Future<void> _save() async {
    saving = true;
    error = null;
    changed();
    final revision = _revision, payload = _payload();
    await _backup();
    if (_disposed) {
      saving = false;
      return;
    }
    try {
      final watch = Stopwatch()..start();
      final data = await api.save(recordId!, payload);
      if (_disposed) return;
      if (await _finish(data)) return;
      if (examInt(data['recordId']) != recordId ||
          data['saved'] == null ||
          data['remainingSec'] == null) {
        throw const FormatException();
      }
      _setRemaining(data, watch.elapsed);
      if (examInt(data['saved'], -1) != payload.length) {
        error = '答案未全部同步，请重试保存';
        return;
      }
      _savedRevision = revision;
      _syncedAnswers.addAll({
        for (final answer in payload)
          answer['questionId'] as int: answer['content'] as String,
      });
      // A sub-second remainder may be rounded to zero by the server. Query
      // once more on the next tick so the server can apply its timeout rule.
      _expiryHandled = false;
      if (!dirty) {
        _draftDebounce?.cancel();
        _storageQueue = _storageQueue
            .then((_) => drafts.clear(recordId!))
            .catchError((Object _) {});
        await _storageQueue;
      }
    } catch (e) {
      if (!_disposed) {
        if (remainingSec == 0 ||
            (e is ApiException &&
                (e.message.contains('已交卷') || e.message.contains('已作废')))) {
          uncertain = true;
        }
        error = _message(e, uncertain ? '请核对考试状态后继续' : '答案尚未同步，请检查网络并重试保存');
      }
    } finally {
      saving = false;
      _nextAutosave = now().add(Duration(seconds: autosaveInterval));
      changed();
    }
  }

  Future<void> submit() async {
    if (busy ||
        uncertain ||
        phase != ExamPhase.answering ||
        remainingSec == 0 ||
        !allowEarlySubmit) {
      return;
    }
    busy = true;
    _debounce?.cancel();
    error = null;
    changed();
    try {
      await _saving;
      if (_disposed || phase != ExamPhase.answering || uncertain) return;
      await _backup();
      if (_disposed) return;
      final data = await api.submit(recordId!, _payload());
      if (_disposed) return;
      if (!await _finish(data)) throw const FormatException();
    } catch (_) {
      if (!_disposed) {
        uncertain = true;
        error = '交卷结果尚未确认，请核对状态后继续';
      }
    } finally {
      busy = false;
      changed();
    }
  }

  /// Read the record before deciding whether another submit is appropriate.
  Future<void> reconcile() async {
    if (busy) return;
    busy = true;
    error = null;
    changed();
    try {
      final info = await api.entry(scheduleId);
      if (_disposed) return;
      final status = examInt(info['recordStatus']);
      if (examInt(info['recordId']) != recordId) throw const FormatException();
      if ([2, 4].contains(status)) {
        final data = await api.start(scheduleId);
        if (!_disposed && !await _finish(data)) throw const FormatException();
      } else if (status == 3) {
        await _finish({'recordId': recordId, 'status': 3, 'abandoned': true});
      } else if (status == 1) {
        uncertain = false;
        _expiryHandled = false;
        error = '尚未交卷，答案已保留，请重新确认交卷';
      } else {
        throw const FormatException();
      }
    } catch (e) {
      if (!_disposed) error = _message(e, '暂时无法核对交卷状态，请稍后重试');
    } finally {
      busy = false;
      changed();
    }
  }

  void _setRemaining(Map<String, dynamic> data, Duration roundTrip) {
    if (data['remainingSec'] == null) throw const FormatException();
    _deadline = now().add(
      Duration(seconds: examInt(data['remainingSec'])) - roundTrip,
    );
  }

  Future<bool> _finish(Map<String, dynamic> data) async {
    final status = examInt(data['status']);
    if (![2, 3, 4].contains(status) &&
        data['submitted'] != true &&
        data['abandoned'] != true) {
      return false;
    }
    final id = examInt(data['recordId']);
    if (id <= 0 || (recordId != null && id != recordId)) {
      throw const FormatException();
    }
    recordId = id;
    result = data;
    phase = ExamPhase.finished;
    uncertain = false;
    error = null;
    _timer?.cancel();
    _debounce?.cancel();
    _draftDebounce?.cancel();
    await _storageQueue;
    try {
      await drafts.clear(id);
    } catch (_) {
      /* Next entry still checks server status. */
    }
    changed();
    return true;
  }

  String _message(Object e, String fallback) {
    if (e is ApiException) {
      if (e.code == 401 || e.statusCode == 401) return '登录已失效，请重新登录';
      final message = e.message;
      if ([
        '考试尚未开始',
        '考试已结束',
        '该考试已取消',
        '本次考试已作废',
        '考试安排不存在或无权访问',
        '候选人档案不存在',
        '题库题目不足',
        '本场考试要求双机位监考',
        '投递流程或笔试阶段缺失',
        '该笔试阶段已经通过',
        '本场笔试尚未生成题目',
        '试卷信息不完整',
      ].any(message.startsWith)) {
        return message;
      }
    }
    return fallback;
  }

  @override
  void dispose() {
    if (phase == ExamPhase.answering && dirty) unawaited(_backup());
    _disposed = true;
    _timer?.cancel();
    _debounce?.cancel();
    _draftDebounce?.cancel();
    super.dispose();
  }
}
