import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../home_models.dart';
import 'home_interview_schedule_card.dart';

class HomeInterviewTimeline extends StatelessWidget {
  const HomeInterviewTimeline({
    super.key,
    required this.interview,
    required this.child,
    required this.isLast,
    required this.now,
  });
  final HomeInterview interview;
  final Widget child;
  final bool isLast;
  final DateTime now;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final local = interview.startTime.toUtc().add(const Duration(hours: 8));
      String two(int value) => value.toString().padLeft(2, '0');
      final time = '${two(local.hour)}:${two(local.minute)}';
      final minutes = interview.endTime
          ?.difference(interview.startTime)
          .inMinutes;
      final duration = minutes != null && minutes > 0 ? '$minutes 分钟' : null;
      final compact =
          constraints.maxWidth < 330 ||
          MediaQuery.textScalerOf(context).scale(1) > 1.3;
      final color = homeInterviewScheduleColor(interview, now);
      final card = Stack(
        children: [
          Positioned(
            left: 8,
            top: 0,
            bottom: 0,
            width: 1.5,
            child: const ColoredBox(color: Color(0xFFDFE9FE)),
          ),
          Padding(
            padding: EdgeInsets.only(left: 23, bottom: isLast ? 0 : 12),
            child: child,
          ),
          Positioned(
            left: 2,
            top: 26,
            child: ExcludeSemantics(
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
          ),
        ],
      );
      final timeText = Text(
        time,
        style: const TextStyle(
          fontSize: 19,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: AppColors.homeInk,
        ),
      );
      if (compact) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 0, 8),
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  timeText,
                  if (duration != null)
                    Text(
                      duration,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.homeMuted,
                      ),
                    ),
                ],
              ),
            ),
            card,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 57,
            child: Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  timeText,
                  if (duration != null) ...[
                    const SizedBox(height: 7),
                    Text(
                      duration,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.homeMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: card),
        ],
      );
    },
  );
}
