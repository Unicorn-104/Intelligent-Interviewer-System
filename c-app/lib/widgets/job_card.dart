import 'package:flutter/material.dart';

import '../models/job.dart';
import '../features/auth/domain/auth_session.dart';
import '../features/jobs/data/job_favorite_api.dart';
import '../screens/job_detail_screen.dart';
import '../theme/app_theme.dart';
import 'home_job_card.dart';

class JobCard extends StatelessWidget {
  const JobCard({
    super.key,
    required this.job,
    required this.session,
    this.onApply,
    this.applying = false,
    this.homeStyle = false,
    this.favoriteApi,
    this.onLoginRequired,
  });

  final Job job;
  final AuthSession session;
  final Future<bool> Function(Job job)? onApply;
  final bool applying;
  final bool homeStyle;
  final JobFavoriteApi? favoriteApi;
  final VoidCallback? onLoginRequired;

  @override
  Widget build(BuildContext context) {
    if (homeStyle) {
      return HomeJobCard(
        job: job,
        session: session,
        onApply: onApply,
        favoriteApi: favoriteApi,
        onLoginRequired: onLoginRequired,
      );
    }
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                JobDetailScreen(job: job, session: session, onApply: onApply),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      job.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    job.salary,
                    style: const TextStyle(
                      color: AppColors.orange,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${job.company}  ·  ${job.city}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (job.tags.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: job.tags.map((tag) => _Tag(label: tag)).toList(),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: job.accent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'AI 匹配 ${job.matchLabel}',
                            style: TextStyle(
                              color: job.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${job.educationLabel} · ${job.experience}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (session.token.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.md),
                    FilledButton(
                      onPressed: job.applied || applying || onApply == null
                          ? null
                          : () => onApply!(job),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(60, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: applying
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(job.applied ? '已投递' : '投递'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}
