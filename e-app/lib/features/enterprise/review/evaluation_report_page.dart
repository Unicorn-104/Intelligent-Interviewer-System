import 'package:flutter/material.dart';

import '../../../config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/resource_url.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/radar_chart.dart';
import '../interview/recording_playback_page.dart';
import '../profile/widgets/profile_avatar_view.dart';
import 'data/review_data_source.dart';
import 'review_view_model.dart';

/// HR 终审的 AI 评估报告。
///
/// 报告由后端在面试结束后用整场逐字稿生成；本页只读取真实接口，
/// 未生成时展示生成进度/失败原因，并支持手动重新生成。
class EvaluationReportPage extends StatefulWidget {
  const EvaluationReportPage({
    super.key,
    required this.review,
    this.dataSource = const ReviewDataSource(),
  });

  final Map<String, dynamic> review;
  final ReviewDataSource dataSource;

  @override
  State<EvaluationReportPage> createState() => _EvaluationReportPageState();
}

class _EvaluationReportPageState extends State<EvaluationReportPage> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  bool _retrying = false;
  String? _error;

  int get _sessionId => asInt(widget.review['sessionId']);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final detail = await widget.dataSource.detail(_sessionId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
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
        _error = '报告加载失败，请稍后重试';
        _loading = false;
      });
    }
  }

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await widget.dataSource.retryReport(_sessionId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(compactSnackBar('已开始重新生成，请稍后下拉刷新'));
      await _load();
    } on ApiException catch (error) {
      if (mounted) showCompactError(context, error.message);
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  Map<String, dynamic> get _data => {...widget.review, ...?_detail};

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final name = '${data['candidateName'] ?? '候选人'}';
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('AI 评估报告')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? PageMessage(
              icon: Icons.cloud_off_outlined,
              title: '报告加载失败',
              message: _error!,
              actionLabel: '重试',
              onAction: _load,
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  _ReportHeader(review: data, name: name),
                  const SizedBox(height: 12),
                  if (!hasGeneratedReport(data))
                    _ReportPendingCard(
                      review: data,
                      retrying: _retrying,
                      onRetry: _retry,
                    )
                  else ...[
                    _ScoreCard(data: data),
                    const SizedBox(height: 12),
                    const _SectionTitle('五维评分明细'),
                    _DimensionCard(data: data),
                    const SizedBox(height: 12),
                    const _SectionTitle('面试总结'),
                    _TextCard(text: '${data['summary'] ?? ''}'),
                    const SizedBox(height: 12),
                    const _SectionTitle('核心优势'),
                    _BulletCard(
                      items: _lines(data['advantages']),
                      color: AppColors.green,
                    ),
                    const SizedBox(height: 12),
                    const _SectionTitle('风险与差距'),
                    _BulletCard(
                      items: [
                        ..._lines(data['risks']),
                        ..._lines(data['gaps']),
                      ],
                      color: AppColors.orange,
                    ),
                    const SizedBox(height: 12),
                    const _SectionTitle('录用建议'),
                    _TextCard(
                      text: '${data['recommendation'] ?? ''}',
                      accent: true,
                    ),
                  ],
                  const SizedBox(height: 12),
                  _HrConclusion(data: data),
                  const SizedBox(height: 12),
                  _EvidenceActions(review: data),
                ],
              ),
            ),
    );
  }

  List<String> _lines(Object? value) {
    if (value is List) {
      return value
          .map((item) => '$item'.trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }
    final text = '${value ?? ''}'.trim();
    if (text.isEmpty) return const [];
    return text
        .split('\n')
        .map((item) => item.trim().replaceFirst(RegExp(r'^[-•]\s*'), ''))
        .where((item) => item.isNotEmpty)
        .toList();
  }
}

class _ReportHeader extends StatelessWidget {
  const _ReportHeader({required this.review, required this.name});

  final Map<String, dynamic> review;
  final String name;

  @override
  Widget build(BuildContext context) {
    final avatar = resolveResourceUrl(
      review['candidateAvatar']?.toString(),
      apiBaseUrl: AppConfig.apiBaseUrl,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        children: [
          ProfileAvatarView(name: name, url: avatar, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${review['positionTitle'] ?? '未关联岗位'} · ${roundLabel(review)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '面试结束：${review['endedAt'] ?? '—'}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          if (hasGeneratedReport(review))
            ScoreRing(score: asDouble(review['overallScore']), size: 64),
        ],
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final dims = parseDimensionScores(data['dimensionScores']);
    final values = [
      for (final key in reviewDimensionLabels.keys)
        asDouble(dims[key]?['score']),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_outlined,
                size: 17,
                color: AppColors.interactive,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'AI 综合评估',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                asDouble(data['overallScore']).toStringAsFixed(1),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.interactive,
                ),
              ),
              const Text(
                ' / 100',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
          Center(
            child: RadarChart(
              values: values,
              labels: reviewDimensionLabels.values.toList(),
              size: 245,
            ),
          ),
        ],
      ),
    );
  }
}

class _DimensionCard extends StatelessWidget {
  const _DimensionCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final dims = parseDimensionScores(data['dimensionScores']);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        children: [
          for (final entry in reviewDimensionLabels.entries)
            _DimensionRow(
              label: entry.value,
              dimension: dims[entry.key] ?? const {},
              last: entry.key == reviewDimensionLabels.keys.last,
            ),
        ],
      ),
    );
  }
}

class _DimensionRow extends StatelessWidget {
  const _DimensionRow({
    required this.label,
    required this.dimension,
    required this.last,
  });

  final String label;
  final Map<String, dynamic> dimension;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final score = asDouble(dimension['score']);
    final evidence = (dimension['evidence'] as List? ?? const [])
        .map((item) => '$item')
        .where((item) => item.trim().isNotEmpty)
        .toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                score.toStringAsFixed(1),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.interactive,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (score / 100).clamp(0, 1),
              minHeight: 6,
              backgroundColor: AppColors.hairline,
              color: AppColors.interactive,
            ),
          ),
          if (evidence.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final quote in evidence.take(2))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Icon(
                        Icons.format_quote_rounded,
                        size: 13,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        quote,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ReportPendingCard extends StatelessWidget {
  const _ReportPendingCard({
    required this.review,
    required this.retrying,
    required this.onRetry,
  });

  final Map<String, dynamic> review;
  final bool retrying;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final generating = isReportGenerating(review);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        children: [
          Icon(
            generating ? Icons.graphic_eq_rounded : Icons.error_outline_rounded,
            size: 34,
            color: generating ? AppColors.interactive : AppColors.orange,
          ),
          const SizedBox(height: 10),
          Text(
            generating ? 'AI 正在生成评估报告' : '报告暂未生成',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            generating
                ? '系统正在转写面试录音、整理候选人陈述并生成五维评分。'
                : reportErrorText(review['reportError']),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: AppColors.muted,
            ),
          ),
          if (generating) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(minHeight: 4),
          ] else ...[
            const SizedBox(height: 14),
            FilledButton(
              onPressed: retrying ? null : onRetry,
              child: Text(retrying ? '正在提交…' : '重新生成报告'),
            ),
          ],
        ],
      ),
    );
  }
}

class _HrConclusion extends StatelessWidget {
  const _HrConclusion({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final status = asInt(data['hrStatus'], fallback: -1);
    if (status < 0) return const SizedBox.shrink();
    final rejected = status == 1 && asInt(data['hrRecommendation']) == 0;
    final comment = '${data['hrComment'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: rejected
            ? AppColors.red.withValues(alpha: .06)
            : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            rejected ? Icons.block_outlined : Icons.verified_outlined,
            size: 20,
            color: rejected ? AppColors.red : AppColors.green,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rejected ? 'HR 终审：已驳回' : 'HR 终审：已通过',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: rejected ? AppColors.red : AppColors.green,
                  ),
                ),
                if (comment.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    comment,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EvidenceActions extends StatelessWidget {
  const _EvidenceActions({required this.review});

  final Map<String, dynamic> review;

  @override
  Widget build(BuildContext context) {
    final transcript = (review['transcript'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final recordingId = asInt(review['recordingId'], fallback: 0);
    if (transcript.isEmpty && recordingId <= 0) {
      return const SizedBox.shrink();
    }
    return Row(
      children: [
        if (transcript.isNotEmpty)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TranscriptPage(rows: transcript),
                ),
              ),
              icon: const Icon(Icons.subject_rounded, size: 18),
              label: Text('逐字稿 ${transcript.length} 条'),
            ),
          ),
        if (transcript.isNotEmpty && recordingId > 0) const SizedBox(width: 10),
        if (recordingId > 0)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      RecordingPlaybackPage(recordingId: recordingId),
                ),
              ),
              icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
              label: const Text('查看回放'),
            ),
          ),
      ],
    );
  }
}

class TranscriptPage extends StatelessWidget {
  const TranscriptPage({super.key, required this.rows});

  final List<Map> rows;

  @override
  Widget build(BuildContext context) {
    final hasRecordingTranscript = rows.any(
      (row) => '${row['intent'] ?? ''}' == 'asr_recording',
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('面试逐字稿')),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        itemCount: rows.length + (hasRecordingTranscript ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, index) {
          if (hasRecordingTranscript && index == 0) {
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.orange.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                '本场逐字稿由面试录像自动转写，未区分说话人；AI 已按问答关系识别候选人陈述。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.orange,
                ),
              ),
            );
          }
          final row = rows[index - (hasRecordingTranscript ? 1 : 0)];
          final content = '${row['content'] ?? ''}'.trim();
          final role = '${row['role'] ?? ''}';
          final intent = '${row['intent'] ?? ''}';
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      intent == 'asr_recording' ? '录音转写' : roleLabel(role),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.interactive,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${row['createdAt'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  content,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 7),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
      ),
    );
  }
}

class _TextCard extends StatelessWidget {
  const _TextCard({required this.text, this.accent = false});

  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent ? AppColors.primarySoft : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Text(
        text.isEmpty ? '暂无内容' : text,
        style: const TextStyle(
          fontSize: 13,
          height: 1.65,
          color: AppColors.ink,
        ),
      ),
    );
  }
}

class _BulletCard extends StatelessWidget {
  const _BulletCard({required this.items, required this.color});

  final List<String> items;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty)
            const Text(
              '暂无内容',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            )
          else
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Icon(Icons.circle, size: 5, color: color),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.55,
                          color: AppColors.ink,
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
}
