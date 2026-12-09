import 'dart:async';

import 'package:flutter/material.dart';

import '../../../api/exam_api.dart' as exam;
import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/page_states.dart';

/// 求职者笔试评分报告。
///
/// 分数固定使用后端系统判分（t_exam_record.erc_total_score），AI 只生成
/// 总体评述、优势、薄弱点、建议和逐题点评；未生成时支持触发并轮询状态。
class ExamReportPage extends StatefulWidget {
  const ExamReportPage({
    super.key,
    required this.recordId,
    this.candidateName = '候选人',
    this.loadReport,
    this.generateReport,
    this.pollInterval = const Duration(seconds: 2),
  });

  final int recordId;
  final String candidateName;
  final Future<Map<String, dynamic>> Function(int recordId)? loadReport;
  final Future<Map<String, dynamic>> Function(int recordId)? generateReport;
  final Duration pollInterval;

  @override
  State<ExamReportPage> createState() => _ExamReportPageState();
}

class _ExamReportPageState extends State<ExamReportPage> {
  static const int _maxPollAttempts = 60;

  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _generating = false;
  String? _error;
  Timer? _timer;
  int _pollAttempts = 0;
  bool _pollPaused = false;

  Future<Map<String, dynamic>> _load(int id) =>
      widget.loadReport?.call(id) ?? exam.getExamAiReport(id);

  Future<Map<String, dynamic>> _generate(int id) =>
      widget.generateReport?.call(id) ?? exam.generateExamAiReport(id);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!silent && mounted) {
      _pollAttempts = 0;
      _pollPaused = false;
      setState(() => _loading = true);
    }
    try {
      final data = await _load(widget.recordId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
      _schedulePoll(data);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = '笔试报告加载失败，请稍后重试';
        _loading = false;
      });
    }
  }

  void _schedulePoll(Map<String, dynamic> data) {
    _timer?.cancel();
    if (_status(data) != 1) {
      _pollAttempts = 0;
      _pollPaused = false;
      return;
    }
    if (_pollAttempts >= _maxPollAttempts) {
      if (!_pollPaused && mounted) setState(() => _pollPaused = true);
      return;
    }
    _pollAttempts++;
    _timer = Timer(widget.pollInterval, () => _refresh(silent: true));
  }

  Future<void> _triggerGenerate() async {
    if (_generating) return;
    _pollAttempts = 0;
    _pollPaused = false;
    setState(() => _generating = true);
    try {
      final data = await _generate(widget.recordId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
      });
      _schedulePoll(data);
    } on ApiException catch (error) {
      if (mounted) showCompactError(context, error.message);
    } catch (_) {
      if (mounted) showCompactError(context, '生成失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  int _status(Map<String, dynamic> data) =>
      int.tryParse('${data['aiStatus'] ?? 0}') ?? 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('笔试评分报告')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? PageMessage(
              icon: Icons.cloud_off_outlined,
              title: '报告加载失败',
              message: _error!,
              actionLabel: '重试',
              onAction: _refresh,
            )
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                children: [
                  _Header(data: _data ?? const {}, name: widget.candidateName),
                  const SizedBox(height: 12),
                  if (_status(_data ?? const {}) == 2 &&
                      _data?['aiReport'] is Map)
                    ..._reportSections(
                      Map<String, dynamic>.from(_data!['aiReport'] as Map),
                    )
                  else
                    _PendingCard(
                      status: _status(_data ?? const {}),
                      error: _data?['aiError']?.toString(),
                      generating: _generating,
                      pollPaused: _pollPaused,
                      onGenerate: int.tryParse('${_data?['passStatus']}') == 2
                          ? null
                          : _triggerGenerate,
                      onRefresh: _refresh,
                    ),
                ],
              ),
            ),
    );
  }

  List<Widget> _reportSections(Map<String, dynamic> report) {
    final sections = <Widget>[];
    final summary = '${report['summary'] ?? ''}'.trim();
    if (summary.isNotEmpty) {
      sections.add(_TextCard(title: '总体评述', text: summary));
      sections.add(const SizedBox(height: 10));
    }
    sections.add(
      _BulletCard(
        title: '优势',
        icon: Icons.trending_up_rounded,
        color: AppColors.success,
        items: _lines(report['strengths']),
      ),
    );
    sections.add(const SizedBox(height: 10));
    sections.add(
      _BulletCard(
        title: '薄弱点',
        icon: Icons.warning_amber_rounded,
        color: AppColors.warning,
        items: _lines(report['weaknesses']),
      ),
    );
    sections.add(const SizedBox(height: 10));
    sections.add(
      _BulletCard(
        title: '改进建议',
        icon: Icons.lightbulb_outline,
        color: AppColors.interactive,
        items: _lines(report['suggestions']),
      ),
    );
    final recommendation = '${report['recommendation'] ?? ''}'.trim();
    if (recommendation.isNotEmpty) {
      sections.add(const SizedBox(height: 10));
      sections.add(
        _TextCard(title: '后续建议', text: recommendation, highlight: true),
      );
    }
    final comments = report['questionComments'];
    if (comments is List && comments.isNotEmpty) {
      sections.add(const SizedBox(height: 10));
      sections.add(_QuestionComments(comments: comments));
    }
    return sections;
  }

  List<String> _lines(Object? raw) {
    if (raw is List) {
      return raw
          .map((item) => '$item'.trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }
    return '$raw'
        .split('\n')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.data, required this.name});

  final Map<String, dynamic> data;
  final String name;

  @override
  Widget build(BuildContext context) {
    final score = data['score'];
    final paperTotal = data['paperTotalScore'];
    final passStatus = int.tryParse('${data['passStatus']}');
    final (passText, passColor) = switch (passStatus) {
      1 => ('通过', AppColors.success),
      0 => ('未通过', AppColors.error),
      2 => ('待主观题评分', AppColors.warning),
      _ => ('未判定', AppColors.textMuted),
    };
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF4F8FF), Color(0xFFFFFFFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDCE8FA)),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 74,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value:
                        (num.tryParse('${data['scoreRate'] ?? 0}') ?? 0).clamp(
                          0,
                          100,
                        ) /
                        100,
                    strokeWidth: 6,
                    backgroundColor: AppColors.hairline,
                    color: passColor,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        score == null ? '—' : '$score',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: passColor,
                        ),
                      ),
                      Text(
                        paperTotal == null ? '分' : '/ $paperTotal',
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${data['paperName'] ?? '笔试'} · ${data['positionTitle'] ?? '岗位未提供'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: passColor.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        passText,
                        style: TextStyle(
                          fontSize: 11,
                          color: passColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (data['passThreshold'] != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '阈值 ${data['passThreshold']}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({
    required this.status,
    required this.error,
    required this.generating,
    required this.pollPaused,
    required this.onGenerate,
    required this.onRefresh,
  });

  final int status;
  final String? error;
  final bool generating;
  final bool pollPaused;
  final Future<void> Function()? onGenerate;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (status == 1) {
      if (pollPaused) {
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AI 报告仍在生成',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                '生成时间较长，可以稍后刷新查看；报告不会丢失。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: onRefresh, child: const Text('刷新状态')),
            ],
          ),
        );
      }
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairline),
        ),
        child: const Row(
          children: [
            SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('AI 正在阅读题目、作答与判分结果，请稍候…')),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_outlined,
                color: AppColors.interactive,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                status == 3 ? 'AI 报告生成失败' : '尚未生成 AI 报告',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            error?.isNotEmpty == true
                ? error!
                : '分数固定使用系统笔试判分，AI 只生成总体评述、优势、薄弱点、建议和逐题点评。',
            style: const TextStyle(
              fontSize: 12,
              height: 1.6,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          if (onGenerate != null)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: generating ? null : onGenerate,
                icon: generating
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(generating ? '正在提交…' : '生成 AI 报告'),
              ),
            )
          else
            const Text(
              '完成主观题评分后才能生成报告。',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          if (status == 3) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onRefresh, child: const Text('刷新状态')),
          ],
        ],
      ),
    );
  }
}

class _TextCard extends StatelessWidget {
  const _TextCard({
    required this.title,
    required this.text,
    this.highlight = false,
  });

  final String title;
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: highlight ? AppColors.primarySoft : AppColors.canvas,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: highlight ? const Color(0xFFC9DCFA) : AppColors.hairline,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            height: 1.7,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ),
  );
}

class _BulletCard extends StatelessWidget {
  const _BulletCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.items,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<String> items;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 7),
        if (items.isEmpty)
          const Text(
            '暂无',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          )
        else
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.65,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    ),
  );
}

class _QuestionComments extends StatelessWidget {
  const _QuestionComments({required this.comments});

  final List<dynamic> comments;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('逐题点评', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        for (final raw in comments)
          if (raw is Map)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '第 ${raw['questionNo'] ?? '-'} 题',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (raw['skillTag'] != null &&
                          '${raw['skillTag']}'.trim().isNotEmpty) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${raw['skillTag']}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.interactive,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${raw['comment'] ?? ''}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.6,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
      ],
    ),
  );
}
