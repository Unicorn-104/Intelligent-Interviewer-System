import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../home_models.dart';
import 'home_interview_avatar.dart';

Color homeInterviewScheduleColor(HomeInterview interview, DateTime now) {
  if (interview.isExpiredAt(now)) return AppColors.homeMuted;
  return switch (interview.status) {
    0 => AppColors.homePrimary,
    1 => AppColors.homeSuccess,
    3 => const Color(0xFF6684AF),
    _ => AppColors.homeMuted,
  };
}

class HomeInterviewScheduleCard extends StatelessWidget {
  const HomeInterviewScheduleCard({
    super.key,
    required this.interview,
    required this.status,
    required this.actions,
    this.onViewJob,
    this.onViewCandidate,
  });
  final HomeInterview interview;
  final Widget status;
  final Widget actions;
  final VoidCallback? onViewJob;
  final VoidCallback? onViewCandidate;

  @override
  Widget build(BuildContext context) {
    final stage = homeText(interview.raw['stageName'], '');
    final order = int.tryParse('${interview.raw['stageOrder']}');
    final round = order != null && order > 0 ? '第 $order 轮' : stage;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.homePrimary.withValues(alpha: .035),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: AppColors.canvas.withValues(alpha: .94),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Colors.white),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('home-interview-job-${interview.id}'),
          onTap: onViewJob,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Tooltip(
                        message: onViewCandidate == null
                            ? '候选人信息暂不可用'
                            : '查看候选人详情',
                        child: Semantics(
                          button: onViewCandidate != null,
                          label: '查看${interview.candidate}的详情',
                          child: GestureDetector(
                            key: ValueKey(
                              'home-interview-candidate-${interview.id}',
                            ),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onViewCandidate?.call(),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  HomeInterviewAvatar(
                                    interview: interview,
                                    scheduleStyle: true,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      interview.candidate,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        height: 1.4,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.homeInk,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Align(
                        alignment: Alignment.topRight,
                        child: status,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  round.isEmpty
                      ? interview.position
                      : '${interview.position} · $round',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: Color(0xFF526687),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.badge_outlined,
                        size: 14,
                        color: AppColors.homeMuted,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '面试官：${homeText(interview.raw['interviewerName'], '未提供')}',
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: AppColors.homeMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.homeBorder),
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
