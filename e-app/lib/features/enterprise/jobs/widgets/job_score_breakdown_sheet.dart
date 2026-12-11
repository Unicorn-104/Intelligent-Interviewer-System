import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../models/job_score_models.dart';

Future<void> showJobScoreBreakdownSheet(
  BuildContext context, {
  required String candidateName,
  required JobStageProgress progress,
  VoidCallback? onAdjustPassScore,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
  ),
  builder: (context) => FractionallySizedBox(
    heightFactor: .84,
    child: _StageProgressSheet(
      candidateName: candidateName,
      progress: progress,
      onAdjustPassScore: onAdjustPassScore,
    ),
  ),
);

class _StageProgressSheet extends StatelessWidget {
  const _StageProgressSheet({
    required this.candidateName,
    required this.progress,
    this.onAdjustPassScore,
  });

  final String candidateName;
  final JobStageProgress progress;
  final VoidCallback? onAdjustPassScore;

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
                '阶段通过情况',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  '$candidateName · ${progress.progressLabel}',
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
                progress.currentScore?.toStringAsFixed(1) ?? '—',
                style: const TextStyle(
                  fontSize: 37,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: AppColors.interactive,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '${progress.currentStageName} · 通过比例 ${progress.currentPassScore == null ? '—' : '${progress.currentPassScore!.toStringAsFixed(0)}%'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (progress.eliminated)
                Container(
                  margin: const EdgeInsets.only(bottom: 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    progress.eliminationLabel,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFFDC2626),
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
                  '通过比例',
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
                  '结果',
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
              for (final item in progress.rows) _row(item),
              if (progress.rows.isEmpty)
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
        _notice(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    key: const Key('score-breakdown-adjust'),
                    onPressed: onAdjustPassScore == null
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            onAdjustPassScore!();
                          },
                    child: const Text('调整通过比例'),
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

  Widget _row(JobStageScoreRow item) {
    final color = _color(item.category);
    final resultColor = item.failed
        ? const Color(0xFFDC2626)
        : item.passed
        ? AppColors.success
        : AppColors.textMuted;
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
              _icon(item.category),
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
              item.scoreLabel,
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
              '${item.passScore.toStringAsFixed(0)}%',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              item.statusLabel,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: resultColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _notice() => Container(
    margin: const EdgeInsets.symmetric(horizontal: 20),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.primarySoft.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Column(
      children: [
        Text(
          '这里展示的是通过比例；笔试通过分按试卷总分 × 比例折算，达到后进入下一阶段，未达到自动淘汰。',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        SizedBox(height: 2),
        Text(
          'AI 初筛、笔试、面试各自独立判定，不再加权折算。',
          style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
        ),
      ],
    ),
  );
}
