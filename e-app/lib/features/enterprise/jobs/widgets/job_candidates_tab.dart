import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../../../widgets/page_states.dart';
import '../../../../widgets/skeleton_list.dart';
import '../../exam/exam_report_page.dart';
import '../../talent/widgets/talent_status_badge.dart';
import '../../talent/widgets/talent_candidate_actions.dart';
import '../../talent/widgets/talent_filter_icon.dart';
import '../../talent/data/talent_detail_data_source.dart';
import '../../talent/models/talent_detail_view_data.dart';
import '../data/job_detail_data_source.dart';
import '../job_score_weight_page.dart';
import '../models/job_detail_view_data.dart';
import '../models/job_score_models.dart';
import 'job_score_breakdown_sheet.dart';

class JobCandidatesTab extends StatefulWidget {
  const JobCandidatesTab({
    super.key,
    required this.detail,
    required this.scores,
    required this.screening,
    required this.onReloadDetail,
    required this.onReloadScores,
    required this.onScreen,
    required this.onOpen,
    this.beforeInvite,
    this.examStageId,
    this.onSendExam,
    required this.loadResume,
    required this.actionsSource,
    required this.job,
    this.workflowRevision = 0,
    this.scoreSource = const JobDetailDataSource(),
  });
  final JobSectionState<JobDetailViewData> detail;
  final JobSectionState<List<Map<String, dynamic>>> scores;
  final bool screening;
  final Future<void> Function() onReloadDetail;
  final Future<void> Function() onReloadScores;
  final VoidCallback onScreen;
  final ValueChanged<Map<String, dynamic>> onOpen;
  final Future<bool> Function(Map<String, dynamic> candidate)? beforeInvite;
  final int? examStageId;
  final Future<void> Function(Map<String, dynamic> candidate)? onSendExam;
  final Future<Map<String, dynamic>> Function(int) loadResume;
  final TalentDetailDataSource actionsSource;
  final TalentJobContext job;
  final int workflowRevision;
  final JobDetailDataSource scoreSource;

  @override
  State<JobCandidatesTab> createState() => _JobCandidatesTabState();
}

class _JobCandidatesTabState extends State<JobCandidatesTab> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _statusFilter;
  String? _stageFilter;
  bool? _scoredFilter;
  bool _sortDescending = true;

  bool get _hasFilters =>
      _statusFilter != null || _stageFilter != null || _scoredFilter != null;

  JobSectionState<JobDetailViewData> get detail => widget.detail;
  JobSectionState<List<Map<String, dynamic>>> get scores => widget.scores;
  bool get screening => widget.screening;
  Future<void> Function() get onReloadDetail => widget.onReloadDetail;
  Future<void> Function() get onReloadScores => widget.onReloadScores;
  VoidCallback get onScreen => widget.onScreen;
  ValueChanged<Map<String, dynamic>> get onOpen => widget.onOpen;
  Future<Map<String, dynamic>> Function(int) get loadResume =>
      widget.loadResume;
  Future<bool> Function(Map<String, dynamic> candidate)? get beforeInvite =>
      widget.beforeInvite;
  int? get examStageId => widget.examStageId;
  Future<void> Function(Map<String, dynamic> candidate)? get onSendExam =>
      widget.onSendExam;
  TalentDetailDataSource get actionsSource => widget.actionsSource;
  TalentJobContext get job => widget.job;
  int get workflowRevision => widget.workflowRevision;
  JobDetailDataSource get scoreSource => widget.scoreSource;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _candidateText(Map<String, dynamic> candidate) => [
    candidate['candidateName'],
    candidate['nickName'],
    candidate['name'],
    candidate['realName'],
    candidate['phone'],
    candidate['statusLabel'],
    candidate['currentStage'],
    candidate['desiredPosition'],
  ].whereType<Object>().join(' ').toLowerCase();

  bool _matches(JobRankedCandidate row) {
    final query = _query.trim().toLowerCase();
    final status = '${row.candidate['statusLabel'] ?? ''}'.trim();
    final stage = '${row.candidate['currentStage'] ?? ''}'.trim();
    final hasScore =
        row.resultScore != null ||
        row.score != null ||
        row.examScoreRate != null;
    return (query.isEmpty || _candidateText(row.candidate).contains(query)) &&
        (_statusFilter == null || status == _statusFilter) &&
        (_stageFilter == null || stage == _stageFilter) &&
        (_scoredFilter == null || hasScore == _scoredFilter);
  }

  int _compareScore(JobRankedCandidate a, JobRankedCandidate b) {
    final left = a.score;
    final right = b.score;
    if (left == null && right != null) return 1;
    if (left != null && right == null) return -1;
    if (left == null && right == null) {
      return a.originalIndex.compareTo(b.originalIndex);
    }
    final comparison = right!.compareTo(left!);
    return _sortDescending ? comparison : -comparison;
  }

  Future<void> _openWeights() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            JobScoreWeightPage(positionId: job.positionId, source: scoreSource),
      ),
    );
    if (changed == true && mounted) await onReloadScores();
  }

  Future<void> _chooseFilters(List<JobRankedCandidate> ranked) async {
    final statuses =
        ranked
            .map((row) => '${row.candidate['statusLabel'] ?? ''}'.trim())
            .where((status) => status.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final stages =
        ranked
            .map((row) => '${row.candidate['currentStage'] ?? ''}'.trim())
            .where((stage) => stage.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    var status = _statusFilter;
    var stage = _stageFilter;
    var scored = _scoredFilter;
    final selected = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            children: [
              const Text(
                '筛选求职者',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              _filterGroup(
                '求职状态',
                ['全部', ...statuses],
                status ?? '全部',
                (value) =>
                    setSheetState(() => status = value == '全部' ? null : value),
              ),
              if (stages.isNotEmpty) ...[
                const SizedBox(height: 12),
                _filterGroup(
                  '招聘阶段',
                  ['全部', ...stages],
                  stage ?? '全部',
                  (value) =>
                      setSheetState(() => stage = value == '全部' ? null : value),
                ),
              ],
              const SizedBox(height: 12),
              _filterGroup(
                'AI评分',
                const ['全部', '已有评分', '待分析'],
                scored == null ? '全部' : (scored! ? '已有评分' : '待分析'),
                (value) => setSheetState(
                  () => scored = value == '全部' ? null : value == '已有评分',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setSheetState(() {
                        status = null;
                        stage = null;
                        scored = null;
                      }),
                      child: const Text('重置'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, {
                        'status': status,
                        'stage': stage,
                        'scored': scored,
                      }),
                      child: const Text('确定'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _statusFilter = selected['status'] as String?;
      _stageFilter = selected['stage'] as String?;
      _scoredFilter = selected['scored'] as bool?;
    });
  }

  Widget _filterGroup(
    String title,
    List<String> options,
    String selected,
    ValueChanged<String> onSelected,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in options)
            ChoiceChip(
              label: Text(option),
              selected: option == selected,
              onSelected: (_) => onSelected(option),
              selectedColor: AppColors.primarySoft,
              labelStyle: TextStyle(
                color: option == selected
                    ? AppColors.interactive
                    : AppColors.bodySoft,
              ),
            ),
        ],
      ),
    ],
  );

  Widget _toolbar() => LayoutBuilder(
    builder: (context, constraints) {
      // 大字号/窄屏把「人岗匹配」换到第二行，避免工具栏横向溢出
      final compact =
          MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
          constraints.maxWidth < 360;
      final sort = Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: const ValueKey('job-candidate-sort'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _sortDescending = !_sortDescending),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 7, 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '阶段得分',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 5),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_drop_up,
                      size: 17,
                      color: _sortDescending
                          ? AppColors.interactive.withValues(alpha: .28)
                          : AppColors.interactive,
                    ),
                    Icon(
                      Icons.arrow_drop_down,
                      size: 17,
                      color: _sortDescending
                          ? AppColors.interactive
                          : AppColors.interactive.withValues(alpha: .28),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      final weight = SizedBox(
        height: 42,
        child: OutlinedButton.icon(
          key: const Key('job-score-weight'),
          onPressed: _openWeights,
          icon: const Icon(Icons.tune, size: 17),
          label: const Text('通过分'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            side: BorderSide(
              color: AppColors.interactive.withValues(alpha: .55),
            ),
          ),
        ),
      );
      final screen = SizedBox(
        height: 42,
        child: FilledButton.icon(
          key: const Key('job-rescreen'),
          onPressed: screening || scores.loading ? null : onScreen,
          icon: const Icon(Icons.auto_awesome_outlined, size: 17),
          label: Text(
            screening ? '\u5206\u6790\u4e2d\u2026' : '\u4eba\u5c97\u5339\u914d',
          ),
        ),
      );
      if (!compact) {
        return Row(
          children: [
            sort,
            const SizedBox(width: 8),
            weight,
            const SizedBox(width: 8),
            Expanded(child: screen),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [sort, weight]),
          const SizedBox(height: 8),
          screen,
        ],
      );
    },
  );

  String _detailMessage(String message) {
    final text = message.trim();
    if (text.contains('网络异常') ||
        text.contains('connection') ||
        text.contains('XMLHttpRequest')) {
      return '请检查网络后重试';
    }
    return text.length > 24 ? '加载失败，请稍后重试' : text;
  }

  @override
  Widget build(BuildContext context) {
    if (detail.loading) {
      return const SkeletonList(rows: 4);
    }
    if (detail.error != null) {
      return PageMessage(
        icon: Icons.cloud_off_outlined,
        title: '求职者加载失败',
        message: _detailMessage(detail.error!),
        onAction: onReloadDetail,
      );
    }
    final data = detail.data;
    if (data == null || data.candidates.isEmpty) {
      return PageMessage(
        icon: Icons.people_outline,
        title: '暂无求职者',
        message: '有求职者投递后，可查看同批候选人的通用评分',
        actionLabel: '刷新',
        onAction: onReloadDetail,
      );
    }
    if (data.tooManyCandidates) {
      return PageMessage(
        icon: Icons.people_outline,
        title: '数据量过大，暂无法完整展示',
        message: '不使用筛选接口替换或截断详情候选人集合',
        onAction: onReloadDetail,
      );
    }
    final ranked = rankJobCandidates(data.candidates, scores.data ?? const []);
    final filtered = ranked.where(_matches).toList()..sort(_compareScore);
    final hasScores = filtered.any(
      (row) =>
          row.candidate['scoreProgress'] != null ||
          row.candidate['currentScore'] != null ||
          row.resultScore != null ||
          row.examScoreRate != null,
    );
    return RefreshIndicator(
      onRefresh: () async {
        await onReloadDetail();
        await onReloadScores();
      },
      child: ListView(
        key: const PageStorageKey('job-candidates-scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onTapOutside: (_) =>
                      FocusManager.instance.primaryFocus?.unfocus(),
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: '搜索姓名 / 求职方向',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: const ValueKey('job-candidate-filter'),
                tooltip: '筛选',
                onPressed: () => _chooseFilters(ranked),
                icon: TalentFilterIcon(
                  color: _hasFilters ? AppColors.interactive : AppColors.ink,
                  size: 25,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _toolbar(),
          if (scores.loading)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: SizedBox(
                height: 2,
                child: LinearProgressIndicator(minHeight: 2),
              ),
            ),
          if (!scores.loading && !hasScores) ...[
            const SizedBox(height: 12),
            const Text('暂无评分数据', style: TextStyle(fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 12),
          for (var index = 0; index < filtered.length; index++) ...[
            JobCandidateCard(
              key: ValueKey(
                'job-candidate-${filtered[index].candidate['talId'] ?? index}',
              ),
              candidate: filtered[index].candidate,
              loadResume: loadResume,
              actionsSource: actionsSource,
              job: job,
              workflowRevision: workflowRevision,
              score: filtered[index].score,
              examScoreRate: filtered[index].examScoreRate,
              beforeInvite: beforeInvite == null
                  ? null
                  : () => beforeInvite!(filtered[index].candidate),
              examStageId: examStageId,
              onSendExam: onSendExam == null
                  ? null
                  : () => onSendExam!(filtered[index].candidate),
              onAdjustWeight: _openWeights,
              onOpen: () => onOpen(filtered[index].candidate),
            ),
            // 紧凑化：卡片间距由 12 略减到 10，连续排列更密集但仍可区分
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class JobCandidateCard extends StatefulWidget {
  const JobCandidateCard({
    super.key,
    required this.candidate,
    required this.score,
    required this.onOpen,
    this.examScoreRate,
    this.beforeInvite,
    this.examStageId,
    this.onSendExam,
    required this.loadResume,
    required this.actionsSource,
    required this.job,
    this.workflowRevision = 0,
    this.onAdjustWeight,
  });
  final Map<String, dynamic> candidate;
  final num? score;
  final num? examScoreRate;
  final VoidCallback onOpen;
  final Future<bool> Function()? beforeInvite;
  final int? examStageId;
  final VoidCallback? onSendExam;
  final Future<Map<String, dynamic>> Function(int) loadResume;
  final TalentDetailDataSource actionsSource;
  final TalentJobContext job;
  final int workflowRevision;
  final VoidCallback? onAdjustWeight;

  @override
  State<JobCandidateCard> createState() => _JobCandidateCardState();
}

class _JobCandidateCardState extends State<JobCandidateCard> {
  late Future<Map<String, dynamic>> _resume;
  int? get _id => jobPositiveId(widget.candidate['talId']);

  @override
  void initState() {
    super.initState();
    _resume = _loadResume();
  }

  @override
  void didUpdateWidget(covariant JobCandidateCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 投递ID或人才ID变化都需重新加载，避免卡片复用后展示上一位候选人的简历
    if (oldWidget.candidate['applicationId'] !=
            widget.candidate['applicationId'] ||
        oldWidget.candidate['talId'] != widget.candidate['talId']) {
      _resume = _loadResume();
    }
  }

  Future<Map<String, dynamic>> _loadResume() async {
    // 岗位投递场景优先按 applicationId 读取企业快照，不读 C-App 当前简历
    final applicationId = jobPositiveId(widget.candidate['applicationId']);
    if (applicationId != null) {
      return widget.actionsSource.loadApplicationResume(applicationId);
    }
    // 无投递ID（历史/异常数据）保留 talId 口径兜底
    return _id == null ? <String, dynamic>{} : await widget.loadResume(_id!);
  }

  Widget _badge(String text, Color color) => Container(
    constraints: const BoxConstraints(minHeight: 22),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(text, style: TextStyle(color: color, fontSize: 11)),
  );

  String _education(Map<String, dynamic>? resume) {
    final raw = resume?['educationList'];
    if (raw is! List) return '学校未填写 · 学历未填写';
    // 与完整资料页一致，使用接口按结束时间倒序返回的最近一条教育记录。
    final entries = raw.whereType<Map>();
    if (entries.isEmpty) return '学校未填写 · 学历未填写';
    final education = entries.first;
    return '${jobValue(education['school'], fallback: '学校未填写')} · ${talentDegree(education['degree'])}';
  }

  Widget _educationLine() => FutureBuilder<Map<String, dynamic>>(
    future: _resume,
    builder: (context, snapshot) => Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            snapshot.connectionState != ConnectionState.done
                ? '教育信息加载中…'
                : snapshot.hasError
                ? '教育信息暂不可用'
                : _education(snapshot.data),
            key: ValueKey('job-candidate-education-$_id'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ),
        if (snapshot.hasError)
          IconButton(
            key: ValueKey('job-candidate-education-retry-$_id'),
            tooltip: '重试教育信息',
            icon: const Icon(Icons.refresh, size: 18),
            onPressed: () {
              final request = _loadResume();
              setState(() {
                _resume = request;
              });
            },
          ),
      ],
    ),
  );

  Widget _identity() {
    final status = jobValue(widget.candidate['statusLabel'], fallback: '状态未提供');
    final stage = jobValue(widget.candidate['currentStage'], fallback: '');
    final (_, statusColor) = TalentStatusBadge.visualFor(
      widget.candidate['statusCode'],
    );
    return LayoutBuilder(
      builder: (context, constraints) => Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth),
            child: Text(
              jobValue(widget.candidate['name'], fallback: '姓名未填写'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          _badge(status, statusColor),
          if (stage.isNotEmpty && stage != status)
            _badge(stage, AppColors.interactive),
        ],
      ),
    );
  }

  Widget _avatar() {
    final name = jobValue(widget.candidate['name'], fallback: '?');
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        shape: BoxShape.circle,
      ),
      child: Text(
        name.characters.first,
        style: const TextStyle(
          color: AppColors.interactive,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _scoring() {
    final progress = JobStageProgress.fromCandidate(widget.candidate);
    final value = progress.currentScore ?? widget.score;
    final label = progress.latest?.categoryLabel ??
        (widget.examScoreRate != null ? '笔试分' : 'AI评分');
    final status = progress.currentStatus;
    final statusColor = status == 'FAILED'
        ? const Color(0xFFDC2626)
        : status == 'PASSED'
        ? AppColors.success
        : AppColors.textMuted;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CompositeRing(
          score: value,
          label: label,
          passScore: progress.currentPassScore,
        ),
        const SizedBox(height: 3),
        Container(
          key: ValueKey('job-stage-status-$_id'),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            progress.eliminated ? '已淘汰' : progress.resultLabel,
            style: TextStyle(
              fontSize: 9.5,
              height: 1.15,
              color: statusColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _scorePanel() {
    final progress = JobStageProgress.fromCandidate(widget.candidate);
    if (!progress.hasData) return const SizedBox.shrink();
    final categories = progress.categories;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: const Color(0xFFF4F8FE),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: ValueKey('job-score-panel-$_id'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => showJobScoreBreakdownSheet(
            context,
            candidateName: jobValue(widget.candidate['name'], fallback: '候选人'),
            progress: progress,
            onAdjustPassScore: widget.onAdjustWeight,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 9, 7, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text(
                      '阶段通过情况',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        progress.eliminationLabel.isNotEmpty
                            ? progress.eliminationLabel
                            : progress.progressLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 12,
                          color: progress.eliminated
                              ? const Color(0xFFDC2626)
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                const Text(
                  '各阶段独立判定，达到通过分进入下一阶段',
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
                const SizedBox(height: 7),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < categories.length; i++) ...[
                      if (i > 0)
                        Container(
                          width: .6,
                          height: 42,
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                          color: AppColors.hairline,
                        ),
                      Expanded(child: _categoryBlock(categories[i])),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryBlock(JobStageCategory category) {
    final color = switch (category.category) {
      'ai' => AppColors.interactive,
      'exam' => const Color(0xFF14B8A6),
      'interview' => const Color(0xFFF97316),
      _ => const Color(0xFF8B5CF6),
    };
    final count = category.countLabel;
    final statusColor = category.pending
        ? AppColors.textMuted
        : category.passed
        ? AppColors.success
        : const Color(0xFFDC2626);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          category.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        if (category.pending)
          Text(
            count.isEmpty ? '待完成' : count,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: color.withValues(alpha: .75),
            ),
          )
        else
          Wrap(
            spacing: 4,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                category.score?.toStringAsFixed(0) ?? '—',
                style: const TextStyle(
                  fontSize: 20,
                  height: 1.05,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              if (count.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: category.completed < category.total
                        ? const Color(0xFFFFEAD5)
                        : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    count,
                    style: TextStyle(
                      fontSize: 10,
                      color: category.completed < category.total
                          ? const Color(0xFFEA580C)
                          : AppColors.interactive,
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 1),
        Text(
          category.pending
              ? '通过分 ${category.passScore.toStringAsFixed(0)}'
              : '${category.passed ? '已通过' : '未通过'} · ${category.passScore.toStringAsFixed(0)} 分',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 9.5, color: statusColor),
        ),
      ],
    );
  }

  Widget _stageTrack() {
    final progress = JobStageProgress.fromCandidate(widget.candidate);
    final stages = progress.stages;
    if (stages.length < 2) return const SizedBox.shrink();
    final first = stages.first;
    final firstPassed = first.passed;
    final last = stages.last;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 9, 0, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 2,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      color: const Color(0xFFDCE3EF),
                    ),
                    Positioned(
                      left: 0,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: first.failed
                              ? const Color(0xFFDC2626)
                              : firstPassed
                              ? AppColors.success
                              : AppColors.interactive,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: last.failed
                              ? const Color(0xFFDC2626)
                              : last.passed
                              ? AppColors.success
                              : const Color(0xFFDCE3EF),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        stages.first.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: firstPassed
                              ? AppColors.success
                              : AppColors.interactive,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        last.name,
                        maxLines: 1,
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: last.failed
                              ? const Color(0xFFDC2626)
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 2),
          const Icon(
            Icons.keyboard_arrow_down,
            size: 18,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _examReportLine() {
    final recordId = jobPositiveId(widget.candidate['examRecordId']);
    if (recordId == null) return const SizedBox.shrink();
    final rawScore = widget.candidate['examScore'];
    final paperScore = widget.candidate['examPaperScore'];
    final scoreText = rawScore == null
        ? '已交卷'
        : '${jobValue(rawScore, fallback: '—')}${paperScore == null ? '' : ' / $paperScore'} 分';
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: InkWell(
        key: ValueKey('job-candidate-exam-report-$_id'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ExamReportPage(
              recordId: recordId,
              candidateName: jobValue(
                widget.candidate['name'],
                fallback: '候选人',
              ),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              const Icon(
                Icons.fact_check_outlined,
                size: 14,
                color: AppColors.interactive,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '笔试 $scoreText',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      const TextSpan(
                        text: ' · 查看评分报告',
                        style: TextStyle(
                          color: AppColors.interactive,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, height: 1.35),
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 14,
                color: AppColors.interactive,
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _isExamStage {
    final type = int.tryParse('${widget.candidate['currentStageType']}');
    if (type != null) return type == 1;
    final currentStageId = int.tryParse(
      '${widget.candidate['currentStageId']}',
    );
    return widget.examStageId != null && currentStageId == widget.examStageId;
  }

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    // 轻微柔和阴影：仅 1 级高度，阴影用低透明度深蓝，避免过重
    elevation: 1,
    shadowColor: const Color(0x141A3C6E),
    child: Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 44),
          child: Padding(
            // 紧凑化：卡片内边距由 12 收紧到 10
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _avatar(),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _identity(),
                          const SizedBox(height: 4),
                          _educationLine(),
                          _examReportLine(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _scoring(),
                  ],
                ),
                _scorePanel(),
                _stageTrack(),
                const SizedBox(height: 6),
                TalentCandidateActions(
                  keyPrefix: 'job-candidate-$_id',
                  workflowRevision: widget.workflowRevision,
                  candidateId: _id,
                  // 求职者真实 userId，用于「打招呼」直接进入聊天页
                  peerId: jobPositiveId(widget.candidate['userId']),
                  name: jobValue(widget.candidate['name'], fallback: '姓名未填写'),
                  source: widget.actionsSource,
                  appStatusCode: widget.candidate['statusCode'],
                  beforeInvite: widget.beforeInvite,
                  examStage: _isExamStage,
                  examRecordId: jobPositiveId(widget.candidate['examRecordId']),
                  onSendExam: widget.onSendExam,
                  job: TalentJobContext(
                    positionId: widget.job.positionId,
                    title: widget.job.title,
                    currentStage: widget.candidate['currentStage']?.toString(),
                    applicationId: jobPositiveId(
                      widget.candidate['applicationId'],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: 44,
          child: Material(
            // 右侧展开区背景改用白色（与卡片同色），不再显示浅灰竖条，仅保留 chevron 图标
            color: AppColors.canvas,
            child: InkWell(
              key: ValueKey('job-candidate-expand-$_id'),
              onTap: _id == null ? null : widget.onOpen,
              child: Semantics(
                button: true,
                enabled: _id != null,
                label: _id == null ? '候选人ID缺失，无法查看详情' : '展开求职者详细信息',
                child: const Center(
                  child: Icon(
                    Icons.chevron_right,
                    size: 24,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _CompositeRing extends StatelessWidget {
  const _CompositeRing({required this.score, required this.label, this.passScore});
  final num? score;
  final String label;
  final num? passScore;

  @override
  Widget build(BuildContext context) {
    final color = score == null
        ? AppColors.textMuted
        : passScore != null
        ? (score! >= passScore! ? AppColors.success : const Color(0xFFDC2626))
        : score! >= 85
        ? AppColors.success
        : score! >= 70
        ? AppColors.interactive
        : AppColors.warning;
    return Semantics(
      label: '$label：${score ?? '暂无评分'}',
      excludeSemantics: true,
      child: SizedBox.square(
        key: const Key('job-composite-ring'),
        dimension: 64,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: score == null ? 0 : score!.clamp(0, 100) / 100,
                strokeWidth: 4.5,
                strokeCap: StrokeCap.round,
                backgroundColor: AppColors.hairline,
                color: color,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(7),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      score?.toStringAsFixed(1) ?? '—',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.1,
                        color: AppColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 8.5,
                        height: 1,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
