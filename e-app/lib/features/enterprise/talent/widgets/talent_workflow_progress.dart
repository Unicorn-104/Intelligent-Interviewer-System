import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../exam/exam_report_page.dart';
import '../../review/evaluation_report_page.dart';
import '../data/talent_detail_data_source.dart';
import '../data/talent_stage_report_loader.dart';
import 'talent_stage_report_sheet.dart';
import '../models/talent_detail_view_data.dart';
import '../models/talent_workflow_progress.dart';

/// 阶段轨道节点分数：score 为原始得分，scoreMax 为满分，status 取 PASSED/FAILED/PENDING。
class TalentStageScore {
  const TalentStageScore({this.score, this.scoreMax, this.status = 'PENDING'});

  final num? score;
  final num? scoreMax;
  final String status;
}

class TalentWorkflowProgress extends StatefulWidget {
  const TalentWorkflowProgress({
    super.key,
    required this.candidateId,
    required this.source,
    this.job,
    this.candidateName = '候选人',
    this.examRecordId,
    this.revision = 0,
    this.aiScore,
    this.stageScores = const <int, TalentStageScore>{},
    this.onOpenAiReport,
  });
  final int? candidateId;
  final TalentDetailDataSource source;
  final TalentJobContext? job;
  final String candidateName;

  /// 当前岗位最近一次已交卷笔试记录，用于直接打开评分报告。
  final int? examRecordId;
  final int revision;

  /// AI 初筛节点分数；为空时不插入 AI 节点。
  final TalentStageScore? aiScore;

  /// 真实流程阶段得分，key 为 stageId；为空时回退旧版小圆点样式。
  final Map<int, TalentStageScore> stageScores;

  /// AI 初筛节点有评分时打开独立评分报告；为空时 AI 节点不可点击。
  final VoidCallback? onOpenAiReport;

  @override
  State<TalentWorkflowProgress> createState() => _TalentWorkflowProgressState();
}

enum _FlowNodeState { passed, failed, current, future }

class _FlowNodeView {
  const _FlowNodeView({
    required this.state,
    this.stage,
    this.score,
    this.isAi = false,
  });

  final _FlowNodeState state;
  final TalentWorkflowStage? stage;
  final TalentStageScore? score;
  final bool isAi;

  String get keyId => isAi ? 'ai' : '${stage!.id}';
  String get name => isAi ? 'AI初筛' : stage!.name;

  _FlowNodeView withState(_FlowNodeState value) =>
      _FlowNodeView(state: value, stage: stage, score: score, isAi: isAi);
}

class _TalentWorkflowProgressState extends State<TalentWorkflowProgress> {
  final _scroll = ScrollController();
  bool _loading = true, _left = false, _right = false, _partial = false;
  String? _error;
  List<TalentWorkflowStage> _stages = [];
  int _request = 0;
  bool _openingStage = false;
  int? _openingStageId;
  OverlayEntry? _hint;
  Timer? _hintTimer;
  double _lastViewport = -1, _lastContent = -1;

  bool get _scoreMode => widget.stageScores.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateEdges);
    _load();
  }

  @override
  void didUpdateWidget(covariant TalentWorkflowProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.candidateId != widget.candidateId ||
        oldWidget.job?.positionId != widget.job?.positionId ||
        oldWidget.job?.currentStage != widget.job?.currentStage ||
        oldWidget.revision != widget.revision ||
        oldWidget.source != widget.source) {
      _load();
    }
  }

  @override
  void dispose() {
    _hideHint();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _hideHint();
    final request = ++_request;
    final candidateId = widget.candidateId;
    final job = widget.job;
    setState(() {
      _loading = true;
      _error = null;
      _partial = false;
    });
    if (candidateId == null || job == null) {
      setState(() {
        _stages = [];
        _loading = false;
      });
      return;
    }
    try {
      final results = await Future.wait<Object>([
        widget.source.loadWorkflow(job.positionId),
        widget.source.loadCandidatePlan(candidateId, job.positionId),
      ]);
      final workflow = results[0] as Map<String, dynamic>;
      final appointments = results[1] as List<Map<String, dynamic>>;
      final sessions = <int, Map<String, dynamic>>{};
      final needed = appointments
          .where(
            (row) =>
                talentId(row['candidateId']) == candidateId &&
                talentId(row['positionId']) == job.positionId &&
                talentId(row['stageId']) != null &&
                int.tryParse('${row['status']}') != 2 &&
                int.tryParse('${row['status']}') != 3,
          )
          .map((row) => talentId(row['sessionId']))
          .whereType<int>()
          .toSet()
          .toList();
      var partial = false;
      // 每批最多三个只读会话查询，不因一个无权访问或缺失的会话清空整个流程。
      for (var start = 0; start < needed.length; start += 3) {
        if (!mounted || request != _request) return;
        await Future.wait(
          needed.skip(start).take(3).map((id) async {
            try {
              sessions[id] = await widget.source.loadWorkflowSession(id);
            } catch (_) {
              partial = true;
            }
          }),
        );
      }
      final stages = talentWorkflowStages(
        workflow: workflow,
        appointments: appointments,
        candidateId: candidateId,
        positionId: job.positionId,
        sessions: sessions,
        currentStage: job.currentStage,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _stages = stages;
        _loading = false;
        _partial = partial;
        _left = false;
        _right = false;
        _lastViewport = -1;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(0);
          _updateEdges();
        }
      });
    } catch (_) {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
          _error = '流程暂不可用';
        });
      }
    }
  }

  void _updateEdges() {
    if (!mounted ||
        !_scroll.hasClients ||
        !_scroll.position.hasContentDimensions) {
      return;
    }
    final left = _scroll.offset > .5;
    final right = _scroll.offset < _scroll.position.maxScrollExtent - .5;
    if (left != _left || right != _right) {
      setState(() {
        _left = left;
        _right = right;
      });
    }
  }

  void _move(bool next) {
    if (!_scroll.hasClients) return;
    final target =
        (_scroll.offset +
                (next ? 1 : -1) * _scroll.position.viewportDimension * .8)
            .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.job == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text(
          '选择岗位后查看流程',
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      );
    }
    if (_loading) {
      return const Padding(
        // 紧凑化：加载态垂直留白 12→8
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }
    if (_error != null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
          TextButton(onPressed: _load, child: const Text('重试')),
        ],
      );
    }
    if (_stages.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text(
          '暂无招聘流程',
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      );
    }
    final scoreNodes = _scoreMode ? _scoreViews() : const <_FlowNodeView>[];
    final nodeCount = scoreNodes.isNotEmpty
        ? scoreNodes.length
        : _stages.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final baseWidth = _scoreMode
                ? math.max(96.0, 90 * scale)
                : math.max(82.0, 72 * scale);
            final overflow = nodeCount * baseWidth > constraints.maxWidth + .5;
            final viewport = math.max(
              1.0,
              constraints.maxWidth - (overflow ? 88 : 0),
            );
            final cellWidth = overflow
                ? baseWidth
                : constraints.maxWidth / nodeCount;
            final contentWidth = cellWidth * nodeCount;
            // 分数节点需要容纳 54dp 圆与下方单行阶段名。
            final height = _scoreMode ? 56 + 14 * scale : 26 + 26 * scale;
            if (_lastViewport != viewport || _lastContent != contentWidth) {
              _lastViewport = viewport;
              _lastContent = contentWidth;
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _updateEdges(),
              );
            }
            return Row(
              children: [
                if (overflow)
                  SizedBox(
                    width: 44,
                    child: _left
                        ? IconButton(
                            key: const Key('talent-flow-prev'),
                            tooltip: '上一阶段',
                            onPressed: () => _move(false),
                            icon: const Icon(Icons.chevron_left),
                          )
                        : null,
                  ),
                Expanded(
                  child: SizedBox(
                    height: height,
                    child: Stack(
                      children: [
                        NotificationListener<ScrollMetricsNotification>(
                          onNotification: (_) {
                            WidgetsBinding.instance.addPostFrameCallback(
                              (_) => _updateEdges(),
                            );
                            return false;
                          },
                          child: SingleChildScrollView(
                            key: const Key('talent-flow-scroll'),
                            controller: _scroll,
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: contentWidth,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (
                                    var index = 0;
                                    index < nodeCount;
                                    index++
                                  )
                                    _node(index, cellWidth, scoreNodes),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (overflow && _left)
                          Positioned(
                            left: 0,
                            top: 0,
                            child: _ellipsis('talent-flow-hidden-left'),
                          ),
                        if (overflow && _right)
                          Positioned(
                            right: 0,
                            top: 0,
                            child: _ellipsis('talent-flow-hidden-right'),
                          ),
                      ],
                    ),
                  ),
                ),
                if (overflow)
                  SizedBox(
                    width: 44,
                    child: _right
                        ? IconButton(
                            key: const Key('talent-flow-next'),
                            tooltip: '下一阶段',
                            onPressed: () => _move(true),
                            icon: const Icon(Icons.chevron_right),
                          )
                        : null,
                  ),
              ],
            );
          },
        ),
        if (_partial)
          Row(
            children: [
              const Expanded(
                child: Text(
                  '部分参加记录待核实',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ),
              IconButton(
                tooltip: '重试参加记录',
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
      ],
    );
  }

  void _hideHint() {
    _hintTimer?.cancel();
    _hintTimer = null;
    _hint?.remove();
    _hint?.dispose();
    _hint = null;
  }

  void _showHint(String text) {
    _hideHint();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _hint = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: IgnorePointer(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Material(
                  color: AppColors.brandDeep,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    child: Text(
                      text,
                      key: const Key('talent-stage-report-hint'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.canvas,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_hint!);
    _hintTimer = Timer(const Duration(seconds: 2), _hideHint);
  }

  Future<void> _showLockedStageHint(_FlowNodeView node) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('talent-flow-locked-dialog'),
        title: const Text('阶段尚未开始'),
        content: Text('该候选人尚未进入「${node.name}」阶段，暂无可查看的评分信息。'),
        actions: [
          TextButton(
            key: const Key('talent-flow-locked-ok'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Future<void> _openStage(TalentWorkflowStage stage) async {
    final candidateId = widget.candidateId;
    final job = widget.job;
    if (_openingStage || candidateId == null || job == null) return;
    final generation = _request;
    _hideHint();
    setState(() {
      _openingStage = true;
      _openingStageId = stage.id;
    });
    try {
      // 笔试节点直接进入系统判分报告，面试节点直接进入 AI 评估报告；
      // 不再绕到首页「更多功能 → 终审」的演示入口。
      if (stage.type == 1) {
        final recordId = widget.examRecordId;
        if (recordId == null) {
          _showHint('暂无笔试评分报告');
          return;
        }
        setState(() => _openingStageId = null);
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ExamReportPage(
              recordId: recordId,
              candidateName: widget.candidateName,
            ),
          ),
        );
        return;
      }
      final sessions = await loadTalentStageSessions(
        source: widget.source,
        candidateId: candidateId,
        positionId: job.positionId,
        stageId: stage.id,
      );
      if (!mounted || generation != _request) return;
      setState(() => _openingStageId = null);
      if (stage.type != null && stage.type! >= 2) {
        final latest = sessions.first;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => EvaluationReportPage(
              review: {
                'sessionId': latest.id,
                'candidateName': widget.candidateName,
                'positionTitle': job.title,
                'round': stage.order,
              },
            ),
          ),
        );
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AppColors.canvas,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
        ),
        builder: (_) => FractionallySizedBox(
          heightFactor: .85,
          child: TalentStageReportSheet(
            stageName: stage.name,
            candidateId: candidateId,
            positionId: job.positionId,
            sessions: sessions,
            source: widget.source,
          ),
        ),
      );
    } catch (error) {
      if (mounted && generation == _request) {
        _showHint(
          error is TalentStageReportNotice ? error.message : talentError(error),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _openingStage = false;
          _openingStageId = null;
        });
      }
    }
  }

  Widget _ellipsis(String key) => IgnorePointer(
    child: Container(
      key: ValueKey(key),
      width: 18,
      height: 24,
      alignment: Alignment.center,
      color: AppColors.canvas,
      child: const Text('...', style: TextStyle(color: AppColors.textMuted)),
    ),
  );

  /// 分数节点序列：AI 初筛（若有分数）在前，随后是真实流程阶段。
  /// 任一节点未通过后，后续节点全部锁定为灰色。
  List<_FlowNodeView> _scoreViews() {
    final nodes = <_FlowNodeView>[];
    if (widget.aiScore != null) {
      nodes.add(
        _FlowNodeView(
          state: _FlowNodeState.future,
          score: widget.aiScore,
          isAi: true,
        ),
      );
    }
    for (final stage in _stages) {
      nodes.add(
        _FlowNodeView(
          state: _FlowNodeState.future,
          stage: stage,
          score: widget.stageScores[stage.id],
        ),
      );
    }
    final states = <_FlowNodeState>[];
    var stopped = false;
    var currentAssigned = false;
    for (final node in nodes) {
      if (stopped) {
        states.add(_FlowNodeState.future);
        continue;
      }
      switch (node.score?.status) {
        case 'FAILED':
          states.add(_FlowNodeState.failed);
          stopped = true;
          break;
        case 'PASSED':
          states.add(_FlowNodeState.passed);
          break;
        default:
          if (!currentAssigned) {
            states.add(_FlowNodeState.current);
            currentAssigned = true;
          } else {
            states.add(_FlowNodeState.future);
          }
      }
    }
    return [
      for (var index = 0; index < nodes.length; index++)
        nodes[index].withState(states[index]),
    ];
  }

  Color _scoreColor(_FlowNodeState state) => switch (state) {
    _FlowNodeState.passed => AppColors.success,
    _FlowNodeState.failed => AppColors.error,
    _FlowNodeState.current => AppColors.interactive,
    _FlowNodeState.future => AppColors.textMuted,
  };

  String _number(num value) {
    final rounded = value.roundToDouble();
    return (value - rounded).abs() < .05
        ? '${rounded.toInt()}'
        : value.toStringAsFixed(1);
  }

  String _scoreStateLabel(_FlowNodeState state) => switch (state) {
    _FlowNodeState.passed => '已通过',
    _FlowNodeState.failed => '未通过，流程已终止',
    _FlowNodeState.current => '当前阶段',
    _FlowNodeState.future => '未开始',
  };

  Widget _scoreNode(int index, double width, List<_FlowNodeView> nodes) {
    final node = nodes[index];
    final stage = node.stage;
    final state = node.state;
    final color = _scoreColor(state);
    final fill = switch (state) {
      _FlowNodeState.passed => const Color(0xFFEAF8F2),
      _FlowNodeState.failed => const Color(0xFFFFF1F2),
      _FlowNodeState.current => const Color(0xFFEFF6FF),
      _FlowNodeState.future => const Color(0xFFF7FAFE),
    };
    final score = node.score?.score;
    final maxScore = node.score?.scoreMax;
    final opening = stage != null && _openingStageId == stage.id;
    final canOpen = stage != null
        ? state != _FlowNodeState.future
        : node.isAi && score != null && widget.onOpenAiReport != null;
    final scoreText = score == null
        ? state == _FlowNodeState.current
              ? '待'
              : '—'
        : _number(score);
    final showMax =
        maxScore != null && (score != null || state == _FlowNodeState.current);
    final scoreTextScaler = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.1);
    final tooltip = [
      node.name,
      _scoreStateLabel(state),
      if (score != null && maxScore != null)
        '${_number(score)}/${_number(maxScore)}',
    ].join(' · ');
    final keyId = node.keyId;
    VoidCallback? onTap;
    if (!_openingStage) {
      if (canOpen) {
        onTap = () {
          if (node.isAi) {
            widget.onOpenAiReport?.call();
            return;
          }
          _openStage(stage!);
        };
      } else if (state == _FlowNodeState.future) {
        // 锁定节点承接点击，避免冒泡到整张候选人卡片进入详情页。
        onTap = () => _showLockedStageHint(node);
      }
    }
    return SizedBox(
      width: width,
      child: InkWell(
        key: ValueKey('talent-flow-stage-$keyId'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 46,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (index > 0)
                    Positioned(
                      left: 0,
                      right: width / 2,
                      top: 21.5,
                      child: Container(
                        key: ValueKey('talent-flow-line-in-$keyId'),
                        height: 3,
                        color: nodes[index - 1].state == _FlowNodeState.passed
                            ? AppColors.success
                            : AppColors.hairline,
                        child: nodes[index - 1].state == _FlowNodeState.passed
                            ? null
                            : const CustomPaint(painter: _DashedGapPainter()),
                      ),
                    ),
                  if (index < nodes.length - 1)
                    Positioned(
                      left: width / 2,
                      right: 0,
                      top: 21.5,
                      child: Container(
                        key: ValueKey('talent-flow-line-$keyId'),
                        height: 3,
                        color: state == _FlowNodeState.passed
                            ? AppColors.success
                            : AppColors.hairline,
                        child: state == _FlowNodeState.passed
                            ? null
                            : const CustomPaint(painter: _DashedGapPainter()),
                      ),
                    ),
                  Container(
                    key: ValueKey('talent-flow-dot-$keyId'),
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: fill,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color.withValues(
                          alpha: state == _FlowNodeState.future ? .55 : 1,
                        ),
                        width: state == _FlowNodeState.future ? 1.5 : 2.5,
                      ),
                      boxShadow: state == _FlowNodeState.current
                          ? [
                              BoxShadow(
                                color: AppColors.interactive.withValues(
                                  alpha: .16,
                                ),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                    child: opening
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: color,
                            ),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                scoreText,
                                maxLines: 1,
                                textScaler: scoreTextScaler,
                                style: TextStyle(
                                  fontSize: 16,
                                  height: 1,
                                  fontWeight: FontWeight.w700,
                                  color: color,
                                ),
                              ),
                              if (showMax)
                                Text(
                                  '/${_number(maxScore)}',
                                  maxLines: 1,
                                  textScaler: scoreTextScaler,
                                  style: const TextStyle(
                                    fontSize: 8.5,
                                    height: 1.05,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Tooltip(
              message: tooltip,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      node.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.15,
                        fontWeight: state == _FlowNodeState.future
                            ? FontWeight.w500
                            : FontWeight.w600,
                        color: state == _FlowNodeState.future
                            ? AppColors.textMuted
                            : color,
                      ),
                    ),
                  ),
                  if (state == _FlowNodeState.future) ...[
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.lock_outline,
                      size: 11,
                      color: AppColors.textMuted,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _node(int index, double width, List<_FlowNodeView> scoreNodes) {
    if (scoreNodes.isNotEmpty) return _scoreNode(index, width, scoreNodes);
    final stage = _stages[index];
    final color = stage.attended
        ? AppColors.success
        : stage.current
        ? AppColors.interactive
        : AppColors.textMuted;
    return SizedBox(
      width: width,
      child: InkWell(
        key: ValueKey('talent-flow-stage-${stage.id}'),
        onTap: _openingStage ? null : () => _openStage(stage),
        borderRadius: BorderRadius.circular(4),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              // 紧凑化：节点行高由 24 收紧到 22
              height: 22,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (index > 0)
                    Positioned(
                      left: 0,
                      right: width / 2,
                      // 连线随节点中心上移（top 11→10），保持水平居中
                      top: 10,
                      child: Container(
                        key: ValueKey('talent-flow-line-in-${stage.id}'),
                        height: 2,
                        color: _stages[index - 1].attended
                            ? AppColors.success
                            : AppColors.hairline,
                      ),
                    ),
                  if (index < _stages.length - 1)
                    Positioned(
                      left: width / 2,
                      right: 0,
                      top: 10,
                      child: Container(
                        key: ValueKey('talent-flow-line-${stage.id}'),
                        height: 2,
                        color: stage.attended
                            ? AppColors.success
                            : AppColors.hairline,
                      ),
                    ),
                  Container(
                    key: ValueKey('talent-flow-dot-${stage.id}'),
                    // 紧凑化：节点外圆 20→18
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .12),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: _openingStageId == stage.id
                        ? SizedBox.square(
                            // 加载圈随内点 10→9
                            dimension: 9,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: color,
                            ),
                          )
                        : Container(
                            // 内点 10→9
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: stage.attended || stage.current
                                  ? color
                                  : AppColors.canvas,
                              shape: BoxShape.circle,
                              border: Border.all(color: color),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            // 紧凑化：节点与阶段文字间距 4→3
            const SizedBox(height: 3),
            Tooltip(
              message:
                  '${stage.name} · ${stage.attended
                      ? '已参加'
                      : stage.current
                      ? '当前阶段，参加情况未核实'
                      : '暂无已参加记录'}',
              child: Text(
                stage.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.15, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 用白色短划覆盖浅灰连线，形成锁定阶段的虚线效果。
class _DashedGapPainter extends CustomPainter {
  const _DashedGapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.canvas;
    const dash = 7.0;
    const gap = 6.0;
    for (var x = dash; x < size.width; x += dash + gap) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, math.min(dash, size.width - x), size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashedGapPainter oldDelegate) => false;
}
