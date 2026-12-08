import 'package:flutter/material.dart';

import '../../../config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/resource_url.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/filter_chips.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
import '../../enterprise/profile/widgets/profile_avatar_view.dart';
import 'data/review_data_source.dart';
import 'evaluation_report_page.dart';
import 'review_view_model.dart';

/// 模块五：HR 终审。
///
/// 列表直接读取已结束面试场次，报告未生成时展示真实生成状态；
/// 终审动作全部走 /enterprise/review 接口，不再使用演示数据。
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, this.dataSource = const ReviewDataSource()});

  final ReviewDataSource dataSource;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  static const _states = ['pending', 'confirmed', 'rejected'];

  List<Map<String, dynamic>>? _reviews;
  bool _loading = true;
  String? _error;
  int _filterIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final rows = await widget.dataSource.list(state: _states[_filterIndex]);
      if (!mounted) return;
      setState(() {
        _reviews = rows;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = '终审列表加载失败，请稍后重试';
        _loading = false;
      });
    }
  }

  void _changeFilter(int index) {
    if (_filterIndex == index) return;
    setState(() => _filterIndex = index);
    _load();
  }

  Future<void> _openReport(Map<String, dynamic> review) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            EvaluationReportPage(review: review, dataSource: widget.dataSource),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _retryReport(Map<String, dynamic> review) async {
    final sessionId = asInt(review['sessionId']);
    try {
      await widget.dataSource.retryReport(sessionId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(compactSnackBar('已开始重新生成，请稍后下拉刷新'));
      await _load();
    } on ApiException catch (error) {
      if (mounted) showCompactError(context, error.message);
    }
  }

  Future<void> _confirm(Map<String, dynamic> review) async {
    if (!hasGeneratedReport(review)) {
      showCompactError(context, '报告尚未生成，暂不能终审');
      return;
    }
    final name = '${review['candidateName'] ?? '候选人'}';
    final finalRound = isFinalRound(review);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认通过'),
        content: Text(
          finalRound
              ? '确认「$name」终面通过后，候选人将进入待发 Offer。'
              : '确认「$name」本轮通过后，系统将按级联规则创建下一轮预约。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认通过'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await widget.dataSource.confirm(
        asInt(review['sessionId']),
        isFinal: finalRound,
        recommendation: 1,
      );
      if (!mounted) return;
      final message = '${result['message'] ?? '已确认通过'}';
      ScaffoldMessenger.of(context).showSnackBar(compactSnackBar(message));
      await _load();
    } on ApiException catch (error) {
      if (mounted) showCompactError(context, error.message);
    }
  }

  Future<void> _adjust(Map<String, dynamic> review) async {
    if (!hasGeneratedReport(review)) {
      showCompactError(context, '报告尚未生成，暂不能调整评分');
      return;
    }
    final sessionId = asInt(review['sessionId']);
    try {
      final detail = await widget.dataSource.detail(sessionId);
      if (!mounted) return;
      final dims = parseDimensionScores(detail['dimensionScores']);
      final adjusted = await showDialog<Map<String, double>>(
        context: context,
        builder: (_) => _AdjustScoreDialog(
          candidateName: '${review['candidateName'] ?? '候选人'}',
          scores: {
            for (final entry in reviewDimensionLabels.entries)
              entry.key: asDouble(dims[entry.key]?['score']),
          },
        ),
      );
      if (adjusted == null || !mounted) return;
      final finalRound = isFinalRound(review);
      final result = await widget.dataSource.adjust(
        sessionId,
        adjusted,
        isFinal: finalRound,
        recommendation: 1,
      );
      var message = '${result['message'] ?? '评分已调整并确认通过'}';
      if (!finalRound) {
        final cascade = await widget.dataSource.cascade(sessionId);
        message = '${cascade['message'] ?? message}';
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(compactSnackBar(message));
      await _load();
    } on ApiException catch (error) {
      if (mounted) showCompactError(context, error.message);
    }
  }

  Future<void> _reject(Map<String, dynamic> review) async {
    final name = '${review['candidateName'] ?? '候选人'}';
    var reason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('驳回「$name」'),
        content: TextField(
          maxLines: 2,
          maxLength: 120,
          onChanged: (value) => reason = value.trim(),
          decoration: const InputDecoration(
            labelText: '淘汰原因',
            hintText: '如：技术深度未达岗位要求',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认驳回'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await widget.dataSource.reject(
        asInt(review['sessionId']),
        reason: reason.isEmpty ? null : reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(compactSnackBar('${result['message'] ?? '已驳回'}'));
      await _load();
    } on ApiException catch (error) {
      if (mounted) showCompactError(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('HR 终审')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: FilterChips(
              labels: const ['待终审', '已通过', '已驳回'],
              selectedIndex: _filterIndex,
              onChanged: _changeFilter,
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const SkeletonList(rows: 4);
    if (_error != null) {
      return PageMessage(
        icon: Icons.cloud_off_outlined,
        title: '加载失败',
        message: _error!,
        actionLabel: '重试',
        onAction: _load,
      );
    }
    final reviews = _reviews ?? const <Map<String, dynamic>>[];
    if (reviews.isEmpty) {
      return PageMessage(
        icon: Icons.fact_check_outlined,
        title: _filterIndex == 0 ? '暂无待终审记录' : '暂无记录',
        message: _filterIndex == 0 ? '面试结束后，AI 评估报告会出现在这里' : '当前筛选下还没有终审记录',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: reviews.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, index) {
          final review = reviews[index];
          return _ReviewCard(
            review: review,
            onOpenReport: () => _openReport(review),
            onRetryReport: () => _retryReport(review),
            onConfirm: () => _confirm(review),
            onAdjust: () => _adjust(review),
            onReject: () => _reject(review),
          );
        },
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.review,
    required this.onOpenReport,
    required this.onRetryReport,
    required this.onConfirm,
    required this.onAdjust,
    required this.onReject,
  });

  final Map<String, dynamic> review;
  final VoidCallback onOpenReport;
  final VoidCallback onRetryReport;
  final VoidCallback onConfirm;
  final VoidCallback onAdjust;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final name = '${review['candidateName'] ?? '候选人'}';
    final status = reviewStatusOf(review);
    final hasReport = hasGeneratedReport(review);
    final generating = isReportGenerating(review);
    final reportError = review['reportError'];
    final avatar = resolveResourceUrl(
      review['candidateAvatar']?.toString(),
      apiBaseUrl: AppConfig.apiBaseUrl,
    );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpenReport,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProfileAvatarView(name: name, url: avatar, size: 44),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _Pill(text: roundLabel(review)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${review['positionTitle'] ?? '未关联岗位'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (hasReport)
                    _ScoreBlock(score: asDouble(review['overallScore']))
                  else
                    _ReportStateDot(generating: generating),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    hasReport
                        ? Icons.auto_awesome_outlined
                        : generating
                        ? Icons.hourglass_top_rounded
                        : Icons.error_outline_rounded,
                    size: 15,
                    color: hasReport
                        ? AppColors.interactive
                        : generating
                        ? AppColors.orange
                        : AppColors.red,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      hasReport
                          ? '${reportStatusText(review)} · 综合 ${asDouble(review['overallScore']).toStringAsFixed(1)}'
                          : generating
                          ? 'AI 正在转写录音并生成评分，请稍后刷新'
                          : '${reportStatusText(review)}：${reportErrorText(reportError)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: hasReport
                            ? AppColors.muted
                            : generating
                            ? AppColors.orange
                            : AppColors.red,
                      ),
                    ),
                  ),
                  if (!hasReport && !generating)
                    TextButton(
                      onPressed: onRetryReport,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      child: const Text('生成报告'),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (status == 'pending')
                if (hasReport)
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 2,
                    runSpacing: 4,
                    children: [
                      TextButton(
                        onPressed: onOpenReport,
                        child: const Text('查看报告'),
                      ),
                      TextButton(
                        onPressed: onAdjust,
                        child: const Text('调整评分'),
                      ),
                      TextButton(
                        onPressed: onReject,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.red,
                        ),
                        child: const Text('驳回'),
                      ),
                      FilledButton(
                        onPressed: onConfirm,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: const Text('通过'),
                      ),
                    ],
                  )
                else
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: onOpenReport,
                      child: const Text('查看进度'),
                    ),
                  )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _StatusPill(status: status),
                    TextButton(
                      onPressed: onOpenReport,
                      child: const Text('查看报告'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
      ),
    );
  }
}

class _ScoreBlock extends StatelessWidget {
  const _ScoreBlock({required this.score});

  final double score;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          score.toStringAsFixed(1),
          style: const TextStyle(
            fontSize: 22,
            height: 1,
            fontWeight: FontWeight.w700,
            color: AppColors.interactive,
          ),
        ),
        const Text(
          '综合评分',
          style: TextStyle(fontSize: 10, color: AppColors.muted),
        ),
      ],
    );
  }
}

class _ReportStateDot extends StatelessWidget {
  const _ReportStateDot({required this.generating});

  final bool generating;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: generating
            ? AppColors.orange.withValues(alpha: .12)
            : AppColors.background,
        shape: BoxShape.circle,
      ),
      child: Icon(
        generating ? Icons.hourglass_top_rounded : Icons.schedule_rounded,
        size: 18,
        color: generating ? AppColors.orange : AppColors.muted,
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final rejected = status == 'rejected';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: rejected
            ? AppColors.red.withValues(alpha: .1)
            : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        rejected ? '已驳回 · 已归档人才库' : '已通过 · 已完成终审',
        style: TextStyle(
          fontSize: 11.5,
          color: rejected ? AppColors.red : AppColors.green,
        ),
      ),
    );
  }
}

class _AdjustScoreDialog extends StatefulWidget {
  const _AdjustScoreDialog({required this.candidateName, required this.scores});

  final String candidateName;
  final Map<String, double> scores;

  @override
  State<_AdjustScoreDialog> createState() => _AdjustScoreDialogState();
}

class _AdjustScoreDialogState extends State<_AdjustScoreDialog> {
  late final Map<String, double> _values = Map.of(widget.scores);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('调整「${widget.candidateName}」评分'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in reviewDimensionLabels.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.value,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          Text(
                            (_values[entry.key] ?? 0).toStringAsFixed(0),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.interactive,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _values[entry.key] ?? 0,
                        min: 0,
                        max: 100,
                        divisions: 100,
                        onChanged: (value) =>
                            setState(() => _values[entry.key] = value),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _values),
          child: const Text('保存并确认'),
        ),
      ],
    );
  }
}
