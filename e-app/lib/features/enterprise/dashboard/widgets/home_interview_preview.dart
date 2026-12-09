import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../talent/data/talent_detail_data_source.dart';
import '../../talent/widgets/talent_interview_reschedule_sheet.dart';
import '../home_models.dart';
import 'home_interview_schedule_card.dart';
import 'home_interview_avatar.dart';

/// 自动化邀约状态：1已自动邀约 2已自动收口 3未参加 5自动邀约失败；0/4 不展示。
String? _autoStatusLabel(Object? raw) {
  final status = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
  return switch (status) {
    1 => '已自动邀约',
    2 => '已自动收口',
    3 => '未参加',
    5 => '自动邀约失败',
    _ => null,
  };
}

/// Shared appointment card with an injectable future meeting entry point.
class HomeInterviewPreview extends StatefulWidget {
  const HomeInterviewPreview({
    super.key,
    required this.interview,
    required this.onOpen,
    this.now,
    this.onViewJob,
    this.onViewCandidate,
    this.onViewDetails,
    this.onReschedule,
    this.rescheduleSource,
    this.onRescheduled,
    this.scheduleStyle = false,
  });

  final HomeInterview interview;
  final VoidCallback onOpen;
  final VoidCallback? onViewJob;
  final VoidCallback? onViewCandidate;
  final VoidCallback? onViewDetails;
  final VoidCallback? onReschedule;
  final TalentDetailDataSource? rescheduleSource;
  final Future<void> Function()? onRescheduled;
  final DateTime Function()? now;
  final bool scheduleStyle;

  @override
  State<HomeInterviewPreview> createState() => _HomeInterviewPreviewState();
}

class _HomeInterviewPreviewState extends State<HomeInterviewPreview>
    with WidgetsBindingObserver {
  bool _rescheduling = false;
  Timer? _boundaryTimer;
  Timer? _hintTimer;
  OverlayEntry? _hintEntry;
  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleBoundary();
  }

  @override
  void didUpdateWidget(covariant HomeInterviewPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleBoundary();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      _scheduleBoundary();
    } else {
      _boundaryTimer?.cancel();
      _hideHint();
    }
  }

  void _scheduleBoundary() {
    _boundaryTimer?.cancel();
    if (!TickerMode.valuesOf(context).enabled ||
        (widget.interview.status != 0 && widget.interview.status != 1)) {
      return;
    }
    final now = _now;
    final future = [
      widget.interview.entryTime,
      widget.interview.startTime,
      ?widget.interview.endTime,
    ].where((time) => time.isAfter(now)).toList()..sort();
    if (future.isEmpty) return;
    _boundaryTimer = Timer(future.first.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleBoundary();
    });
  }

  @override
  void dispose() {
    _boundaryTimer?.cancel();
    _hideHint();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Widget _detail(
    IconData icon,
    String label,
    String value, {
    Color textColor = AppColors.textSecondary,
  }) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textMuted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$label：$value',
            style: TextStyle(color: textColor, fontSize: 12, height: 1.3),
          ),
        ),
      ],
    ),
  );

  void _showStartHint() {
    final interview = widget.interview;
    final message = switch (interview.status) {
      2 => '面试已取消',
      3 => '面试已完成',
      0 || 1 => _now.isBefore(interview.entryTime)
          ? '面试开始前5分钟可进入'
          : '面试已失效',
      _ => '面试状态暂不可用',
    };
    _showHint(message);
  }

  Future<void> _reschedule() async {
    if (_rescheduling) return;
    final interview = widget.interview;
    if ((interview.status != 0 && interview.status != 1) ||
        !interview.startTime.isAfter(_now)) {
      _showHint('仅未开始且未取消的面试可以改期');
      return;
    }
    final source = widget.rescheduleSource;
    if (source == null) return;
    _hideHint();
    setState(() => _rescheduling = true);
    try {
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: false,
        enableDrag: false,
        backgroundColor: AppColors.canvas,
        builder: (_) => FractionallySizedBox(
          heightFactor: .9,
          child: TalentInterviewRescheduleSheet(
            appointment: interview.raw,
            source: source,
            now: widget.now,
          ),
        ),
      );
      if (mounted) await widget.onRescheduled?.call();
    } finally {
      if (mounted) setState(() => _rescheduling = false);
    }
  }

  void _showHint(String message) {
    _hideHint();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _hintEntry = OverlayEntry(
      builder: (_) => Positioned.fill(
        left: 16,
        right: 16,
        child: IgnorePointer(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Semantics(
                liveRegion: true,
                child: Material(
                  key: const ValueKey('home-interview-hint'),
                  color: AppColors.brandDeep,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.canvas,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_hintEntry!);
    _hintTimer = Timer(const Duration(seconds: 2), _hideHint);
  }

  void _hideHint() {
    _hintTimer?.cancel();
    _hintTimer = null;
    _hintEntry?.remove();
    _hintEntry?.dispose();
    _hintEntry = null;
  }

  (Widget, Widget) _actions(bool enabled) {
    final interview = widget.interview;
    final button = GestureDetector(
      key: ValueKey('home-interview-action-${interview.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? null : _showStartHint,
      child: AbsorbPointer(
        absorbing: !enabled,
        child: OutlinedButton(
          key: ValueKey('home-interview-${interview.id}'),
          onPressed: enabled
              ? () {
                  if (interview.canEnterAt(_now)) {
                    widget.onOpen();
                  } else {
                    _showStartHint();
                  }
                }
              : null,
          style: OutlinedButton.styleFrom(
            minimumSize: Size(0, widget.scheduleStyle ? 36 : 42),
            tapTargetSize: widget.scheduleStyle
                ? MaterialTapTargetSize.shrinkWrap
                : null,
            textStyle: widget.scheduleStyle
                ? Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 12)
                : null,
            shape: widget.scheduleStyle
                ? RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  )
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            backgroundColor: enabled ? AppColors.interactive : AppColors.canvas,
            foregroundColor: enabled ? AppColors.canvas : AppColors.textMuted,
            disabledForegroundColor: AppColors.textMuted,
            side: BorderSide(
              color: enabled ? AppColors.interactive : AppColors.hairline,
            ),
          ),
          child: const Text('开始面试'),
        ),
      ),
    );
    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 6,
      runSpacing: 4,
      children: [
        if (widget.onViewDetails != null)
          TextButton(
            key: ValueKey('home-interview-details-${interview.id}'),
            onPressed: widget.onViewDetails,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(fontSize: 12),
            ),
            child: const Text('详情'),
          ),
        if (widget.onReschedule != null || widget.rescheduleSource != null)
          OutlinedButton(
            key: ValueKey('job-interview-reschedule-${interview.id}'),
            onPressed: _rescheduling
                ? null
                : widget.onReschedule ?? _reschedule,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, widget.scheduleStyle ? 36 : 42),
              tapTargetSize: widget.scheduleStyle
                  ? MaterialTapTargetSize.shrinkWrap
                  : null,
              textStyle: widget.scheduleStyle
                  ? Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontSize: 12)
                  : null,
              shape: widget.scheduleStyle
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    )
                  : null,
              foregroundColor: widget.scheduleStyle
                  ? AppColors.homePrimary
                  : null,
              padding: const EdgeInsets.symmetric(horizontal: 11),
            ),
            child: const Text('改期'),
          ),
        button,
      ],
    );
    return (button, actions);
  }

  @override
  Widget build(BuildContext context) {
    final interview = widget.interview;
    final now = _now;
    final expired = interview.isExpiredAt(now);
    final (label, icon, baseColor) = expired
        ? ('已失效', Icons.event_busy_outlined, AppColors.textMuted)
        : switch (interview.status) {
            0 => ('待面试', Icons.schedule, AppColors.warning),
            1 => ('已确认', Icons.check_circle_outline, AppColors.interactive),
            2 => ('已取消', Icons.cancel_outlined, AppColors.textMuted),
            3 => ('已完成', Icons.task_alt_rounded, AppColors.success),
            _ => ('状态未知', Icons.help_outline, AppColors.textMuted),
          };
    final color = widget.scheduleStyle
        ? homeInterviewScheduleColor(interview, now)
        : baseColor;
    final detailColor = expired ? AppColors.textMuted : AppColors.textSecondary;
    final enabled = interview.canEnterAt(now);
    final status = Container(
      key: ValueKey('home-interview-status-${interview.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: widget.scheduleStyle
            ? color.withValues(alpha: .08)
            : AppColors.canvas.withValues(alpha: .72),
        border: Border.all(color: color.withValues(alpha: .32)),
        borderRadius: BorderRadius.circular(widget.scheduleStyle ? 14 : 8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label, style: TextStyle(color: color, fontSize: 12)),
          ),
        ],
      ),
    );
    if (widget.scheduleStyle) {
      final (_, actions) = _actions(enabled);
      return HomeInterviewScheduleCard(
        interview: interview,
        status: status,
        actions: actions,
        onViewJob: widget.onViewJob,
        onViewCandidate: widget.onViewCandidate,
      );
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: .16),
            color.withValues(alpha: .07),
            AppColors.canvas,
          ],
          stops: const [0, .3, .55],
        ),
      ),
      child: Material(
        color: AppColors.canvas.withValues(alpha: 0),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('home-interview-job-${interview.id}'),
          onTap: widget.onViewJob,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Tooltip(
                      message: widget.onViewCandidate == null
                          ? '候选人信息暂不可用'
                          : '查看候选人详情',
                      child: Semantics(
                        button: widget.onViewCandidate != null,
                        label: '查看${interview.candidate}的详情',
                        child: GestureDetector(
                          key: ValueKey(
                            'home-interview-candidate-${interview.id}',
                          ),
                          behavior: HitTestBehavior.opaque,
                          // Always consume avatar taps; never fall through to the job card.
                          onTap: () => widget.onViewCandidate?.call(),
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Center(
                              child: HomeInterviewAvatar(
                                interview: interview,
                                expired: expired,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            interview.candidate,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: expired
                                  ? AppColors.textMuted
                                  : AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            interview.position,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: expired
                                  ? AppColors.textMuted
                                  : AppColors.brand,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (_autoStatusLabel(interview.raw['autoStatus']) !=
                              null) ...[
                            const SizedBox(height: 3),
                            Text(
                              _autoStatusLabel(interview.raw['autoStatus'])!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: expired
                                    ? AppColors.textMuted
                                    : AppColors.brand,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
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
                LayoutBuilder(
                  builder: (context, constraints) {
                    final details = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _detail(
                          Icons.badge_outlined,
                          '面试官',
                          homeText(interview.raw['interviewerName'], '未提供'),
                          textColor: detailColor,
                        ),
                        _detail(
                          Icons.access_time_rounded,
                          '开始时间',
                          HomeInterview.formatServerTime(interview.startTime)
                              .substring(0, 16),
                          textColor: detailColor,
                        ),
                        _detail(
                          Icons.event_available_outlined,
                          '结束时间',
                          interview.endTime == null
                              ? '未提供'
                              : HomeInterview.formatServerTime(
                                  interview.endTime!,
                                ).substring(0, 16),
                          textColor: detailColor,
                        ),
                      ],
                    );
                    final (button, actions) = _actions(enabled);
                    final scale = MediaQuery.textScalerOf(context).scale(1);
                    if (constraints.maxWidth >= 300 * scale) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(child: details),
                          const SizedBox(width: 8),
                          SizedBox(
                            width:
                                widget.onReschedule == null &&
                                    widget.rescheduleSource == null
                                ? 88
                                : 150,
                            child: Align(
                              alignment: Alignment.bottomRight,
                              child:
                                  widget.onReschedule == null &&
                                      widget.rescheduleSource == null
                                  ? button
                                  : actions,
                            ),
                          ),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        details,
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child:
                              widget.onReschedule == null &&
                                  widget.rescheduleSource == null
                              ? button
                              : actions,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
