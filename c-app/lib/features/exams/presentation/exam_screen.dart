import 'dart:async';
import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../auth/domain/auth_session.dart';
import '../../../theme/app_theme.dart';
import '../data/exam_api.dart';
import '../data/exam_draft_store.dart';
import '../domain/exam_question.dart';
import 'exam_controller.dart';
import 'exam_visuals.dart';

class ExamScreen extends StatefulWidget {
  const ExamScreen({
    super.key,
    required this.session,
    required this.scheduleId,
    this.controller,
  });
  final AuthSession session;
  final int scheduleId;
  final ExamController? controller;
  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> with WidgetsBindingObserver {
  ApiClient? _client;
  late final ExamController c;
  bool _leaving = false, _allowPop = false, _confirming = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      c = widget.controller!;
    } else {
      _client = ApiClient();
      c = ExamController(
        api: ExamApi(_client!, widget.session.token),
        scheduleId: widget.scheduleId,
        drafts: ExamDraftStore(
          backend: _client!.baseUrl,
          userId: widget.session.userId,
        ),
      );
    }
    WidgetsBinding.instance.addObserver(this);
    unawaited(c.load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (c.phase != ExamPhase.answering) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(c.uncertain ? c.reconcile() : c.save(force: true));
    } else if (state == AppLifecycleState.paused) {
      unawaited(c.save(force: true));
    }
  }

  Future<void> _leave() async {
    if (_leaving || c.busy) return;
    _leaving = true;
    if (c.phase == ExamPhase.answering) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('暂时离开笔试？'),
          content: Text(
            c.uncertain
                ? '交卷结果尚未确认，返回后可重新进入核对。'
                : '答案将尝试保存。离开后计时继续，请在截止前返回完成交卷。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('继续答题'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('暂时离开'),
            ),
          ],
        ),
      );
      if (leave != true) {
        _leaving = false;
        return;
      }
      await c.save(force: true);
    }
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _submit() async {
    if (_confirming || !c.canSubmit) return;
    _confirming = true;
    FocusScope.of(context).unfocus();
    final unanswered = c.questions.length - c.answeredCount;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认交卷？'),
        content: Text(
          unanswered > 0
              ? '还有 $unanswered 道题未作答，交卷后不能继续修改。'
              : '已完成全部作答，交卷后不能继续修改。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('继续检查'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认交卷'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (!mounted || accepted != true) return;
    await c.submit();
  }

  void _select(int index) {
    FocusScope.of(context).unfocus();
    c.selectQuestion(index);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _answerSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.6,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('答题卡', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('蓝色表示已作答，描边表示当前题目。'),
                const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: List.generate(c.questions.length, (i) {
                        final answered = (c.answers[c.questions[i].id] ?? '')
                            .trim()
                            .isNotEmpty;
                        return SizedBox(
                          width: 48,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              backgroundColor: answered
                                  ? AppColors.primarySoft
                                  : AppColors.canvas,
                              foregroundColor: AppColors.brand,
                              side: BorderSide(
                                color: i == c.index
                                    ? AppColors.interactive
                                    : AppColors.hairline,
                                width: i == c.index ? 2 : 1,
                              ),
                            ),
                            onPressed: () {
                              Navigator.pop(context);
                              _select(i);
                            },
                            child: Text((i + 1).toString()),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      return PopScope(
        canPop: _allowPop,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) unawaited(_leave());
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: '返回聊天',
              onPressed: c.busy ? null : _leave,
              icon: const Icon(Icons.arrow_back),
            ),
            backgroundColor: Colors.transparent,
            title: c.phase == ExamPhase.answering
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '共 ${c.questions.length} 题 · 总分 ${c.result['totalScore'] ?? c.entry['totalScore'] ?? '—'} 分',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  )
                : const Text('笔试'),
            actions: [
              if (c.phase == ExamPhase.answering)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: TextButton.icon(
                    onPressed: _answerSheet,
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.brandDeep,
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(
                      Icons.grid_view_rounded,
                      color: AppColors.interactive,
                      size: 18,
                    ),
                    label: const Text('答题卡'),
                  ),
                ),
            ],
          ),
          backgroundColor: const Color(0xFFF6F9FF),
          body: SafeArea(
            child: CustomPaint(
              painter: const ExamPageBackground(),
              child: SizedBox.expand(
                child: switch (c.phase) {
                  ExamPhase.loading => const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('正在读取笔试信息…'),
                      ],
                    ),
                  ),
                  ExamPhase.answering => _answering(),
                  ExamPhase.preparation => _preparation(),
                  ExamPhase.blocked => _preparation(),
                  ExamPhase.awaitingQuestions => _preparation(),
                  ExamPhase.finished => _finished(),
                  _ => _unavailable(),
                },
              ),
            ),
          ),
          bottomNavigationBar: c.phase == ExamPhase.answering
              ? _navigation()
              : [
                  ExamPhase.preparation,
                  ExamPhase.blocked,
                  ExamPhase.awaitingQuestions,
                ].contains(c.phase)
              ? _preparationNavigation()
              : null,
        ),
      );
    },
  );

  Widget _surface(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFDDE8FF)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x082B7FFF),
          blurRadius: 18,
          offset: Offset(0, 5),
        ),
      ],
    ),
    child: child,
  );

  Widget _preparation() {
    final status = examInt(c.entry['recordStatus']);
    final completed = [2, 4].contains(status);
    final running = status == 1;
    final blocked = c.phase == ExamPhase.blocked;
    final empty = c.phase == ExamPhase.awaitingQuestions;
    final subtitle = (c.entry['positionTitle'] ?? '').toString();
    final count = c.entry['questionCount'];
    final countLabel = count == null || examInt(count) <= 0
        ? '待确认'
        : '$count 题';
    final auto =
        c.submitRule['autoSubmit'] ?? c.submitRule['autoSubmitOnTimeout'];
    final autoSubmit = ![false, 0, 'false', '0'].contains(auto);
    final attempts = examInt(c.entry['maxAttempts']);
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ExamHero(),
          _surface(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF5AB1FF), Color(0xFF1879FF)],
                        ),
                      ),
                      child: const Icon(
                        Icons.code_rounded,
                        size: 30,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.title,
                            style: const TextStyle(
                              color: AppColors.brandDeep,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                color: AppColors.bodySoft,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      blocked
                          ? '暂不可作答'
                          : empty
                          ? '未获取到试题'
                          : completed
                          ? '已交卷'
                          : running
                          ? '进行中'
                          : '待开始',
                      style: const TextStyle(
                        color: AppColors.interactive,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(color: Color(0xFFDCE7FF)),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final items = [
                      _stat(
                        Icons.schedule,
                        '考试时长',
                        c.entry['durationMin'] == null
                            ? '待确认'
                            : "${c.entry['durationMin']} 分钟",
                      ),
                      _stat(Icons.layers_outlined, '题目数量', countLabel),
                      _stat(
                        Icons.star_border_rounded,
                        '总分',
                        c.entry['totalScore'] == null
                            ? '待确认'
                            : "${c.entry['totalScore']} 分",
                      ),
                    ];
                    return Wrap(
                      spacing: 8,
                      runSpacing: 16,
                      children: [
                        for (final item in items)
                          SizedBox(
                            width: (constraints.maxWidth - 16) / 3,
                            child: item,
                          ),
                      ],
                    );
                  },
                ),
                if (c.entry['startAt'] != null) ...[
                  const SizedBox(height: 18),
                  Text(
                    '开放时间：${c.entry['startAt']}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    '截止时间：${c.entry['endAt'] ?? '—'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _surface(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.assignment_outlined,
                      color: AppColors.interactive,
                      size: 24,
                    ),
                    SizedBox(width: 10),
                    Text(
                      '考试须知',
                      style: TextStyle(
                        color: AppColors.brandDeep,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(color: Color(0xFFE6EEFF)),
                const SizedBox(height: 6),
                _notice('请在安静的环境中作答，确保网络稳定。'),
                _notice('作答期间尽量保持页面打开。暂时离开后计时继续，请及时返回。'),
                _notice(
                  autoSubmit
                      ? '作答时间到后，系统将按考试规则自动收卷。'
                      : '本场未启用超时自动交卷，请在截止前完成提交。',
                ),
                _notice(
                  attempts > 0
                      ? '本场安排最多 $attempts 次作答，实际可用次数以考试记录为准。'
                      : '请合理安排作答时间，已交卷的答案不能修改。',
                ),
                if (running) _notice('你已开始本场笔试，点击继续答题可恢复作答，计时不会重置。'),
              ],
            ),
          ),
          if (c.error != null) ...[
            const SizedBox(height: 16),
            _surface(
              Text(c.error!, style: const TextStyle(color: AppColors.warning)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _preparationNavigation() {
    final status = examInt(c.entry['recordStatus']);
    final blocked = c.phase == ExamPhase.blocked;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: ExamPrimaryButton(
                label: c.phase == ExamPhase.awaitingQuestions
                    ? '重新获取题目'
                    : [2, 4].contains(status)
                    ? '查看笔试结果'
                    : status == 1
                    ? '继续答题'
                    : '开始笔试',
                onPressed: c.busy || blocked ? null : () => c.enter(),
              ),
            ),
            if (blocked)
              TextButton(
                onPressed: c.busy ? null : c.load,
                child: const Text('重新检查'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _stat(IconData icon, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Icon(icon, color: AppColors.interactive, size: 25),
      const SizedBox(height: 6),
      Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted, fontSize: 12),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppColors.brandDeep,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );

  Widget _notice(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Icon(Icons.circle, size: 7, color: AppColors.interactive),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.body,
              fontSize: 13,
              height: 1.65,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _answering() {
    final question = c.questions[c.index];
    final seconds = c.remainingSec;
    final hours = (seconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final remainder = (seconds % 60).toString().padLeft(2, '0');
    final progress = c.answeredCount / c.questions.length;
    return LayoutBuilder(
      builder: (context, viewport) => SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x142B7FFF),
                      blurRadius: 16,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Icon(
                      Icons.schedule,
                      color: seconds <= 60
                          ? AppColors.red
                          : AppColors.interactive,
                      size: 25,
                    ),
                    const Text(
                      '剩余时间',
                      style: TextStyle(color: AppColors.bodySoft, fontSize: 15),
                    ),
                    Text(
                      '$hours:$minutes:$remainder',
                      key: const ValueKey('exam-countdown'),
                      style: TextStyle(
                        color: seconds <= 60
                            ? AppColors.red
                            : AppColors.interactive,
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (c.error != null || c.storageError != null || seconds == 0) ...[
              _surface(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.error ?? c.storageError ?? '作答时间已到，正在确认考试状态…',
                      style: const TextStyle(color: AppColors.warning),
                    ),
                    if (!c.busy && !c.saving)
                      TextButton(
                        onPressed: c.uncertain
                            ? c.reconcile
                            : () => c.save(force: true),
                        child: Text(c.uncertain ? '核对交卷状态' : '重试保存'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            Container(
              constraints: BoxConstraints(
                minHeight: (viewport.maxHeight - 115).clamp(260, 1000),
              ),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFDFFFFFF),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFF0F5FF)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: '第 '),
                            TextSpan(
                              text: '${c.index + 1}',
                              style: const TextStyle(
                                color: AppColors.interactive,
                                fontSize: 23,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const TextSpan(text: ' 题'),
                            TextSpan(
                              text: ' / 共 ${c.questions.length} 题',
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          ],
                        ),
                        style: const TextStyle(
                          color: AppColors.brandDeep,
                          fontSize: 15,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '答题进度：${(progress * 100).round()}%',
                            style: const TextStyle(
                              color: AppColors.brandDeep,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 65,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 6,
                                backgroundColor: const Color(0xFFDCE9FF),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: Color(0xFFEAF1FC)),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              question.type == 3
                                  ? Icons.balance_outlined
                                  : question.type == 5
                                  ? Icons.code
                                  : Icons.assignment_outlined,
                              size: 18,
                              color: AppColors.interactive,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              question.typeLabel,
                              style: const TextStyle(
                                color: AppColors.interactive,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (question.score.isNotEmpty)
                        Text(
                          '（${question.score} 分）',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 15,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SelectableText(
                    question.content,
                    style: const TextStyle(
                      color: AppColors.brandDeep,
                      fontSize: 18,
                      height: 1.65,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (question.allowsMultiple) ...[
                    Text(
                      question.type == 6 ? '请按题干要求选择一个或多个答案' : '可选择多个答案',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (question.hasChoices)
                    ...question.options.map((option) {
                      final selected = question
                          .selected(c.answers[question.id] ?? '')
                          .contains(option.key);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Material(
                          color: selected
                              ? AppColors.primarySoft
                              : AppColors.canvas,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: selected
                                  ? AppColors.interactive
                                  : AppColors.hairline,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: !c.editable
                                ? null
                                : () {
                                    if (question.allowsMultiple) {
                                      final values = question.selected(
                                        c.answers[question.id] ?? '',
                                      );
                                      selected
                                          ? values.remove(option.key)
                                          : values.add(option.key);
                                      c.setAnswer(
                                        question.id,
                                        (values.toList()..sort()).join(','),
                                      );
                                    } else {
                                      c.setAnswer(question.id, option.key);
                                    }
                                  },
                            child: Semantics(
                              selected: selected,
                              button: true,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 18,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      question.allowsMultiple
                                          ? (selected
                                                ? Icons.check_box
                                                : Icons.check_box_outline_blank)
                                          : (selected
                                                ? Icons.radio_button_checked
                                                : Icons.radio_button_unchecked),
                                      color: selected
                                          ? AppColors.interactive
                                          : AppColors.muted,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        question.type == 3
                                            ? option.text
                                            : '${option.key}  ${option.text}',
                                        style: const TextStyle(
                                          color: AppColors.brandDeep,
                                          fontSize: 17,
                                          height: 1.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  if (!question.hasChoices)
                    _WrittenAnswer(
                      key: ValueKey(question.id),
                      answer: c.answers[question.id] ?? '',
                      enabled: c.editable,
                      coding: question.type == 5,
                      onChanged: (value) => c.setAnswer(question.id, value),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navigation() => SafeArea(
    top: false,
    child: Container(
      color: AppColors.canvas,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!c.allowEarlySubmit)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '本场不允许提前交卷，时间到后按考试规则收卷',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          Row(
            children: [
              Icon(
                c.saving
                    ? Icons.sync
                    : c.dirty
                    ? Icons.cloud_upload_outlined
                    : Icons.cloud_done_outlined,
                size: 16,
                color: AppColors.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  c.busy
                      ? '正在交卷…'
                      : c.saving
                      ? '正在保存答案…'
                      : c.error != null
                      ? '保存状态需确认'
                      : c.dirty
                      ? '答案待同步'
                      : '答案已同步',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: c.busy || c.saving || c.uncertain
                    ? null
                    : () => c.save(force: true),
                child: const Text('保存'),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    foregroundColor: AppColors.interactive,
                    side: const BorderSide(color: AppColors.interactive),
                    minimumSize: const Size(0, 50),
                  ),
                  onPressed: c.index == 0 || c.busy
                      ? null
                      : () => _select(c.index - 1),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.arrow_back, size: 20),
                      SizedBox(width: 8),
                      Text('上一题'),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ExamPrimaryButton(
                  onPressed: c.busy
                      ? null
                      : c.index < c.questions.length - 1
                      ? () => _select(c.index + 1)
                      : c.canSubmit
                      ? _submit
                      : null,
                  label: c.index < c.questions.length - 1
                      ? '下一题'
                      : c.allowEarlySubmit
                      ? '交卷'
                      : '等待收卷',
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _unavailable() => SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: _surface(
      Column(
        children: [
          Icon(
            c.phase == ExamPhase.awaitingQuestions
                ? Icons.hourglass_empty_rounded
                : Icons.event_busy_outlined,
            size: 56,
            color: AppColors.muted,
          ),
          const SizedBox(height: 18),
          Text(
            c.title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          if (c.phase == ExamPhase.awaitingQuestions) ...[
            const Text(
              '未获取到试题',
              style: TextStyle(
                color: AppColors.brand,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(c.error ?? '笔试暂不可用，请稍后重试', textAlign: TextAlign.center),
          if (c.entry['startAt'] != null) ...[
            const SizedBox(height: 16),
            Text('开放时间：${c.entry['startAt']}'),
            Text('截止时间：${c.entry['endAt'] ?? '—'}'),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: c.busy ? null : c.enter,
            child: Text(
              c.phase == ExamPhase.awaitingQuestions ? '重新获取题目' : '重新检查',
            ),
          ),
          TextButton(onPressed: _leave, child: const Text('返回聊天')),
        ],
      ),
    ),
  );

  Widget _finished() {
    final abandoned =
        c.result['abandoned'] == true || examInt(c.result['status']) == 3;
    final pass = examInt(c.result['passStatus'], -1);
    final graded = examInt(c.result['status']) == 4 && [0, 1].contains(pass);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: _surface(
        Column(
          children: [
            const SizedBox(height: 20),
            Icon(
              abandoned ? Icons.event_busy_outlined : Icons.task_alt_rounded,
              size: 72,
              color: abandoned ? AppColors.warning : AppColors.green,
            ),
            const SizedBox(height: 20),
            Text(
              abandoned ? '本次笔试已作废' : '交卷成功',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text(
              c.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              abandoned
                  ? '已超过作答时间，请联系招聘者。'
                  : c.result['auto'] == true
                  ? '时间已到，系统已按考试规则收卷。'
                  : '答案已提交，请耐心等待评阅。',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (graded) ...[
              if (c.result['earnedScore'] != null)
                Text(
                  '${c.result['earnedScore']} 分',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
              Text(pass == 1 ? '笔试通过' : '笔试未通过'),
            ] else if (!abandoned)
              const Text('成绩待评阅', style: TextStyle(color: AppColors.muted)),
            if (c.result['submitAt'] != null) ...[
              const SizedBox(height: 16),
              Text('交卷时间：${c.result['submitAt']}'),
            ],
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _leave, child: const Text('返回聊天')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    if (widget.controller == null) c.dispose();
    _client?.close();
    super.dispose();
  }
}

class _WrittenAnswer extends StatefulWidget {
  const _WrittenAnswer({
    super.key,
    required this.answer,
    required this.enabled,
    required this.coding,
    required this.onChanged,
  });
  final String answer;
  final bool enabled, coding;
  final ValueChanged<String> onChanged;
  @override
  State<_WrittenAnswer> createState() => _WrittenAnswerState();
}

class _WrittenAnswerState extends State<_WrittenAnswer> {
  late final _text = TextEditingController(text: widget.answer);
  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    enabled: widget.enabled,
    onChanged: widget.onChanged,
    minLines: widget.coding ? 10 : 6,
    maxLines: null,
    keyboardType: TextInputType.multiline,
    textInputAction: TextInputAction.newline,
    autocorrect: !widget.coding,
    enableSuggestions: !widget.coding,
    style: TextStyle(
      fontFamily: widget.coding ? 'monospace' : null,
      color: AppColors.body,
    ),
    decoration: InputDecoration(
      hintText: widget.coding ? '在此填写代码或解题过程' : '在此填写你的答案',
      alignLabelWithHint: true,
      labelText: widget.coding ? '代码 / 解题过程' : '你的答案',
    ),
  );
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }
}
