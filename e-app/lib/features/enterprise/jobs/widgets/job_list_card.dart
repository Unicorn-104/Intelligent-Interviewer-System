import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';

class JobListCard extends StatelessWidget {
  static const hotApplicationThreshold = 5;
  const JobListCard({
    super.key,
    required this.job,
    required this.onOpen,
    required this.onApplicants,
    this.onInterests,
    required this.onToggle,
    this.changing = false,
  });

  final Map<String, dynamic> job;
  final VoidCallback onOpen;
  final VoidCallback onApplicants;
  final VoidCallback? onInterests;
  final VoidCallback onToggle;
  final bool changing;

  int? get id => int.tryParse('${job['posId']}');
  int? get status => int.tryParse('${job['status']}');
  String text(Object? value, String fallback) =>
      value?.toString().trim().isNotEmpty == true
      ? value.toString().trim()
      : fallback;
  int? _count(Iterable<String> keys) {
    for (final key in keys) {
      if (!job.containsKey(key) || job[key] == null) continue;
      final value = int.tryParse('${job[key]}');
      if (value != null && value >= 0) return value;
    }
    return null;
  }

  int? get applicants => _count(['applicantCount']);
  bool get isHotRecruiting =>
      status == 1 && (applicants ?? 0) >= hotApplicationThreshold;
  int? get views => _count(['viewCount', 'views', 'browseCount']);
  int? get interests =>
      _count(['favoriteCount', 'collectCount', 'interestCount']);

  String _displayCount(int? value) => value == null ? '—' : '$value';

  String get _statusLabel => switch (status) {
    1 => '在招',
    0 => '已下线',
    2 => '暂停',
    _ => '状态未知',
  };

  String get salary {
    num? amount(Object? raw) {
      final value = num.tryParse('$raw');
      return value != null && value.isFinite && value > 0 ? value : null;
    }

    String k(num value) =>
        (value / 1000).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    final low = amount(job['salaryMin']);
    final high = amount(job['salaryMax']);
    if (low == null && high == null) return '面议';
    if (high == null) return '${k(low!)}K起·月薪';
    if (low == null) return '${k(high)}K以内·月薪';
    return '${k(low)}-${k(high)}K·月薪';
  }

  List<String> get tags {
    const education = {1: '中专', 2: '大专', 3: '本科', 4: '硕士', 5: '博士'};
    Object? jd = job['jdJson'];
    if (jd is String) {
      try {
        jd = jsonDecode(jd);
      } on FormatException {
        jd = null;
      }
    }
    final skills = <String>{};
    if (jd is Map && jd['skills'] is List) {
      for (final item in jd['skills'] as List) {
        if (item is String && item.trim().isNotEmpty) {
          skills.add(item.trim());
        }
      }
    }
    return [
      ?education[int.tryParse('${job['education']}')],
      if (text(job['experience'], '').isNotEmpty) text(job['experience'], ''),
      ...skills.take(2),
    ];
  }

  Widget _stat(
    String label,
    int? value,
    String name, {
    bool clickable = false,
    VoidCallback? onTap,
  }) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _displayCount(value),
          key: ValueKey('job-stat-$name-$id'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
        ),
      ],
    );
    final description = value == null ? '$label统计暂未提供' : '$label $value 人';
    return Expanded(
      child: Semantics(
        label: clickable ? '$description，查看求职者' : description,
        button: clickable,
        excludeSemantics: true,
        child: Tooltip(
          message: description,
          child: clickable
              ? InkWell(
                  key: ValueKey('job-applicants-$id'),
                  onTap: id == null || value == null ? null : onTap,
                  borderRadius: BorderRadius.circular(4),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 46),
                    child: Center(child: content),
                  ),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 46),
                  child: Center(child: content),
                ),
        ),
      ),
    );
  }

  Widget _hotBadge() => Tooltip(
    message: '在招且累计投递达到 $hotApplicationThreshold',
    child: Container(
      key: ValueKey('job-hot-$id'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.jobsHotSoft,
        borderRadius: BorderRadius.circular(7),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            size: 13,
            color: AppColors.jobsHot,
          ),
          SizedBox(width: 2),
          Text(
            '热招',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.jobsHot,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _information({int titleLines = 1}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(
            child: Text(
              text(job['title'], '未命名岗位'),
              maxLines: titleLines,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: AppColors.homeInk,
              ),
            ),
          ),
          if (isHotRecruiting) ...[const SizedBox(width: 5), _hotBadge()],
        ],
      ),
      const SizedBox(height: 3),
      Text(
        salary,
        style: const TextStyle(
          color: AppColors.homeSalary,
          fontSize: 15,
          height: 1.35,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 5),
      Row(
        children: [
          const Icon(
            Icons.apartment_outlined,
            size: 12,
            color: AppColors.homeMuted,
          ),
          const SizedBox(width: 3),
          Expanded(
            child: Text(
              '${text(job['dept'], '部门未填写')} · ${text(job['city'], '城市未填写')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                height: 1.4,
                color: AppColors.homeMuted,
              ),
            ),
          ),
        ],
      ),
      if (tags.isNotEmpty) ...[
        const SizedBox(height: 7),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final tag in tags)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.homeBlueSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  tag,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: AppColors.interactive,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
      ],
    ],
  );

  Widget _statistics() => Row(
    key: ValueKey('job-statistics-$id'),
    children: [
      _stat('看过', views, 'views'),
      _stat(
        '投递',
        applicants,
        'applicants',
        clickable: true,
        onTap: onApplicants,
      ),
      _stat(
        '感兴趣',
        interests,
        'interests',
        clickable: onInterests != null,
        onTap: onInterests,
      ),
    ],
  );

  Widget _statusButton(BuildContext context) => FilledButton(
    key: ValueKey('job-status-$id'),
    style: FilledButton.styleFrom(
      minimumSize: const Size(68, 46),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      backgroundColor: status == 1 ? AppColors.success : AppColors.hairline,
      foregroundColor: status == 1 ? AppColors.canvas : AppColors.textSecondary,
      disabledBackgroundColor: status == 1
          ? AppColors.success.withValues(alpha: .55)
          : AppColors.hairline,
      disabledForegroundColor: status == 1
          ? AppColors.canvas
          : AppColors.textSecondary,
      textStyle: Theme.of(context).textTheme.labelLarge
          ?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    onPressed: changing || id == null || !const [0, 1, 2].contains(status)
        ? null
        : onToggle,
    child: Text(changing ? '处理中…' : _statusLabel),
  );

  @override
  Widget build(BuildContext context) => Card(
    key: ValueKey('job-list-card-$id'),
    margin: EdgeInsets.zero,
    elevation: 0,
    color: AppColors.canvas.withValues(alpha: .96),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: AppColors.canvas),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: ValueKey('job-open-$id'),
      onTap: id == null ? null : onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 360dp 宽手机的卡片内宽约 300dp，应保留与宽屏一致的右侧
            // 统计/状态布局；仅超窄卡片或特大字号切换为紧凑布局。
            final compact =
                constraints.maxWidth < 280 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final narrow = constraints.maxWidth < 330;
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _information(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _statistics()),
                      const SizedBox(width: 10),
                      _statusButton(context),
                    ],
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _information(titleLines: narrow ? 2 : 1)),
                const SizedBox(width: 8),
                SizedBox(
                  width: 132,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _statistics(),
                      const SizedBox(height: 2),
                      _statusButton(context),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
