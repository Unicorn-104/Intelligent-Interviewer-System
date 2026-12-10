import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/job_score_models.dart';

Future<void> showJobScoreBreakdownSheet(
  BuildContext context, {
  required String candidateName,
  required JobCompositeScore score,
  VoidCallback? onAdjustWeight,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
  ),
  builder: (context) => FractionallySizedBox(
    heightFactor: .84,
    child: _ScoreBreakdownSheet(
      candidateName: candidateName,
      score: score,
      onAdjustWeight: onAdjustWeight,
    ),
  ),
);

class _ScoreBreakdownSheet extends StatelessWidget {
  const _ScoreBreakdownSheet({
    required this.candidateName,
    required this.score,
    this.onAdjustWeight,
  });

  final String candidateName;
  final JobCompositeScore score;
  final VoidCallback? onAdjustWeight;

  Color _color(String category) => switch (category) {
    'ai' => AppColors.interactive,
    'exam' => const Color(0xFF14B8A6),
    'interview' => const Color(0xFFF97316),
    _ => const Color(0xFF8B5CF6),
  };

  IconData _icon(String category) => switch (category) {
    'ai' => Icons.psychology_outlined,
    'exam' => Icons.fact_check_outlined,
    'interview' => Icons.forum_outlined,
    _ => Icons.build_outlined,
  };

  String _categoryOf(JobScoreBreakdownItem item) => item.key == 'ai'
      ? 'ai'
      : switch (item.categoryLabel) {
          '笔试' => 'exam',
          '面试' => 'interview',
          '实操' => 'practice',
          _ => 'stage',
        };

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      children: [
        const SizedBox(height: 8),
        Container(
          width: 38,
          height: 4,
          decoration: BoxDecoration(
            color: const Color(0xFFD5DCE8),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
          child: Row(
            children: [
              const Text(
                '成绩构成',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  '$candidateName · ${score.completedParts}/${score.totalParts} 项已完成',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              IconButton(
                key: const Key('score-breakdown-close'),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, size: 22),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                score.finalScore?.toStringAsFixed(1) ?? '—',
                style: const TextStyle(
                  fontSize: 37,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: AppColors.interactive,
                ),
              ),
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(bottom: 3),
                child: Text(
                  '综合分',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (score.completedWeight > 0 && score.completedWeight < 99.9)
                Container(
                  margin: const EdgeInsets.only(bottom: 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '按 ${score.completedWeight.toStringAsFixed(0)}% 权重折算',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.interactive,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(flex: 5, child: Text('')),
              Expanded(
                flex: 2,
                child: Text(
                  '得分',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  '权重',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  '加权',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            children: [
              for (final item in score.breakdown) _row(item, _categoryOf(item)),
              if (score.breakdown.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    '暂无可展示的阶段成绩',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
            ],
          ),
        ),
        _formula(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    key: const Key('score-breakdown-adjust'),
                    onPressed: onAdjustWeight == null
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            onAdjustWeight!();
                          },
                    child: const Text('调整权重'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    key: const Key('score-breakdown-ok'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('知道了'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _row(JobScoreBreakdownItem item, String category) {
    final color = _color(category);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: AppColors.hairline.withValues(alpha: .7),
            width: .6,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: color.withValues(alpha: item.completed ? .12 : .06),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              _icon(category),
              size: 16,
              color: item.completed ? color : AppColors.textMuted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                color: item.completed ? AppColors.ink : AppColors.textMuted,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              item.completed ? item.score?.toStringAsFixed(0) ?? '—' : '待完成',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: item.completed ? 16 : 12,
                fontWeight: FontWeight.w600,
                color: item.completed ? AppColors.ink : AppColors.textMuted,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${item.weight.toStringAsFixed(0)}%',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: item.completed
                    ? AppColors.textSecondary
                    : AppColors.textMuted,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              item.completed ? item.weighted?.toStringAsFixed(1) ?? '—' : '—',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: item.completed ? AppColors.ink : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _formula() => Container(
    margin: const EdgeInsets.symmetric(horizontal: 20),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.primarySoft.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        Text(
          '已计入权重 ${score.completedWeight.toStringAsFixed(0)}%，加权分 ${score.weightedScore.toStringAsFixed(1)}',
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        if (score.formulaLabel.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            score.formulaLabel,
            key: const Key('score-breakdown-formula'),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppColors.interactive,
            ),
          ),
        ],
        const SizedBox(height: 2),
        const Text(
          '未完成阶段不按 0 分计算，完成后自动更新',
          style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
        ),
      ],
    ),
  );
}
