import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import 'interview_schedule_art.dart';

/// Calendar controls stay visible while the selected day's records load or fail.
class HomeInterviewCalendar extends StatefulWidget {
  const HomeInterviewCalendar({
    super.key,
    required this.selectedDate,
    required this.today,
    required this.onDateSelected,
    required this.child,
    this.count,
    this.highlightSelection = true,
    this.summaryLabel,
    this.scheduleStyle = false,
    this.onToday,
  });

  final DateTime selectedDate;
  final DateTime today;
  final ValueChanged<DateTime> onDateSelected;
  final int? count;
  final Widget child;
  final bool highlightSelection;
  final String? summaryLabel;
  final bool scheduleStyle;
  final VoidCallback? onToday;

  @override
  State<HomeInterviewCalendar> createState() => _HomeInterviewCalendarState();
}

class _HomeInterviewCalendarState extends State<HomeInterviewCalendar> {
  bool _expanded = false;

  String _dateKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  void _move(int direction) {
    final selected = widget.selectedDate;
    final month = DateTime(selected.year, selected.month + direction);
    final lastDay = DateUtils.getDaysInMonth(month.year, month.month);
    widget.onDateSelected(
      DateTime(month.year, month.month, selected.day.clamp(1, lastDay)),
    );
  }

  Widget _day(DateTime date) {
    final selected =
        widget.highlightSelection &&
        DateUtils.isSameDay(date, widget.selectedDate);
    final today = DateUtils.isSameDay(date, widget.today);
    return Semantics(
      label: '${date.year}年${date.month}月${date.day}日${today ? '，今天' : ''}',
      selected: selected,
      button: true,
      excludeSemantics: true,
      child: TextButton(
        key: ValueKey('home-calendar-day-${_dateKey(date)}'),
        onPressed: () => widget.onDateSelected(date),
        style: TextButton.styleFrom(
          minimumSize: Size(0, widget.scheduleStyle ? 46 : 38),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          backgroundColor: selected
              ? (widget.scheduleStyle
                    ? const Color(0xFF2878F0)
                    : AppColors.homePrimary)
              : (widget.scheduleStyle ? Colors.transparent : AppColors.canvas),
          foregroundColor: selected ? AppColors.canvas : AppColors.homeInk,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: today && !selected
                  ? AppColors.homeBlue
                  : (selected ? AppColors.homePrimary : Colors.transparent),
            ),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: widget.scheduleStyle ? 17 : 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              if (widget.scheduleStyle)
                Container(
                  margin: const EdgeInsets.only(top: 3),
                  width: 3,
                  height: 3,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _action({
    required String key,
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) => IconButton(
    key: ValueKey(key),
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      minimumSize: const Size(32, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.zero,
      foregroundColor: widget.scheduleStyle
          ? AppColors.homePrimary
          : AppColors.homeMuted,
      backgroundColor:
          key == 'home-calendar-previous' || key == 'home-calendar-next'
          ? AppColors.homeBlueSoft.withValues(alpha: .7)
          : AppColors.canvas,
    ),
    icon: Icon(icon, size: 18),
  );

  Widget _monthHeader(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${widget.selectedDate.year}年${widget.selectedDate.month}月',
              style: TextStyle(
                color: AppColors.homeInk,
                fontSize: widget.scheduleStyle ? 19 : 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 8),
                _action(
                  key: 'home-calendar-previous',
                  tooltip: '上个月',
                  icon: Icons.chevron_left_rounded,
                  onPressed: () => _move(-1),
                ),
                const SizedBox(width: 4),
                _action(
                  key: 'home-calendar-next',
                  tooltip: '下个月',
                  icon: Icons.chevron_right_rounded,
                  onPressed: () => _move(1),
                ),
              ],
            ),
          ],
        ),
        if (widget.count != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.homeBlueSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 15,
                  color: AppColors.homePrimary,
                ),
                const SizedBox(width: 6),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${widget.count}',
                        style: const TextStyle(
                          color: AppColors.homePrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const TextSpan(text: ' 场面试'),
                    ],
                  ),
                  key: const ValueKey('home-calendar-count'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.homePrimary,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _header(BuildContext context) {
    if (!widget.scheduleStyle) return _monthHeader(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final art =
            constraints.maxWidth > 340 &&
            MediaQuery.textScalerOf(context).scale(1) <= 1.2;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (art)
              const Positioned(
                right: 74,
                top: -12,
                width: 56,
                height: 50,
                child: InterviewScheduleArt(),
              ),
            Padding(
              padding: EdgeInsets.only(
                right: art ? 138 : 76,
                top: 4,
                bottom: 8,
              ),
              child: _monthHeader(context),
            ),
            Positioned(
              right: 36,
              top: 4,
              child: _action(
                key: 'home-calendar-today',
                tooltip: '跳转到今天',
                icon: Icons.today_outlined,
                onPressed:
                    widget.onToday ?? () => widget.onDateSelected(widget.today),
              ),
            ),
            Positioned(
              right: 0,
              top: 4,
              child: _action(
                key: 'home-interviews-calendar-toggle',
                tooltip: _expanded ? '收起月历' : '展开月历',
                icon: _expanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _summary() => Row(
    key: const ValueKey('home-calendar-summary'),
    children: [
      Container(
        width: 2,
        height: 14,
        decoration: BoxDecoration(
          color: AppColors.homePrimary,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          widget.summaryLabel ?? _dateKey(widget.selectedDate),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.homeInk,
          ),
        ),
      ),
      const SizedBox(width: 8),
      _action(
        key: 'home-calendar-today',
        icon: Icons.today_outlined,
        tooltip: '跳转到今天',
        onPressed: () => widget.onDateSelected(widget.today),
      ),
      if (!widget.scheduleStyle)
        _action(
          key: 'home-calendar-expand',
          icon: _expanded
              ? Icons.unfold_less_rounded
              : Icons.calendar_month_outlined,
          tooltip: _expanded ? '收起月历' : '展开月历',
          onPressed: () => setState(() => _expanded = !_expanded),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final selected = widget.selectedDate;
    final start = _expanded
        ? DateTime(selected.year, selected.month)
        : DateTime(selected.year, selected.month, selected.day);
    final first = DateTime(
      start.year,
      start.month,
      start.day - start.weekday + 1,
    );
    final monthDays = DateUtils.getDaysInMonth(selected.year, selected.month);
    final weeks = _expanded ? (start.weekday - 1 + monthDays + 6) ~/ 7 : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(context),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final label in const ['一', '二', '三', '四', '五', '六', '日'])
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var week = 0; week < weeks; week++) ...[
          if (week > 0) const SizedBox(height: 4),
          Row(
            children: [
              for (var day = 0; day < 7; day++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Builder(
                      builder: (context) {
                        final date = DateTime(
                          first.year,
                          first.month,
                          first.day + week * 7 + day,
                        );
                        if (_expanded && date.month != selected.month) {
                          return const SizedBox(height: 38);
                        }
                        return _day(date);
                      },
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        const Divider(height: 1, color: AppColors.hairline),
        const SizedBox(height: 6),
        if (!widget.scheduleStyle) ...[_summary(), const SizedBox(height: 12)],
        widget.child,
      ],
    );
  }
}

class HomeInterviewEmptyState extends StatelessWidget {
  const HomeInterviewEmptyState({super.key, this.title = '当日暂无面试安排'});
  final String title;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('home-interview-empty-state'),
    width: double.infinity,
    child: Column(
      children: [
        SizedBox(
          height: 76,
          width: double.infinity,
          child: ExcludeSemantics(
            child: CustomPaint(painter: _InterviewSchedulePainter()),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: AppColors.homeInk,
          ),
        ),
        const SizedBox(height: 14),
      ],
    ),
  );
}

class _InterviewSchedulePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate((size.width - 112) / 2, 0);
    canvas.scale(.8, .8);
    const blue = AppColors.homePrimary;
    canvas.drawCircle(
      const Offset(70, 46),
      44,
      Paint()..color = AppColors.homeBlueSoft,
    );
    canvas.drawOval(
      const Rect.fromLTWH(24, 82, 96, 9),
      Paint()..color = blue.withValues(alpha: .07),
    );
    final paper = RRect.fromRectAndRadius(
      const Rect.fromLTWH(35, 16, 68, 62),
      const Radius.circular(10),
    );
    canvas.drawRRect(paper, Paint()..color = AppColors.canvas);
    canvas.drawRRect(
      paper,
      Paint()
        ..color = AppColors.homeBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    void line(Offset start, Offset end, Color color, double width) =>
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = color
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round,
        );
    line(const Offset(36, 34), const Offset(102, 34), AppColors.homeSky, 2);
    line(const Offset(51, 10), const Offset(51, 23), blue, 3.5);
    line(const Offset(86, 10), const Offset(86, 23), blue, 3.5);
    for (final x in [50.0, 67.0, 84.0]) {
      for (final y in [47.0, 61.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - 3, y - 3, 6, 6),
            const Radius.circular(2),
          ),
          Paint()
            ..color = x == 67 && y == 47
                ? AppColors.homeBlue
                : AppColors.homeSky,
        );
      }
    }
    canvas.drawCircle(
      const Offset(103, 69),
      19,
      Paint()..color = AppColors.canvas,
    );
    canvas.drawCircle(const Offset(103, 69), 16, Paint()..color = blue);
    line(const Offset(103, 60), const Offset(103, 70), AppColors.canvas, 2.4);
    line(const Offset(103, 70), const Offset(110, 74), AppColors.canvas, 2.4);
    canvas.drawCircle(
      const Offset(22, 32),
      3,
      Paint()..color = AppColors.homeBlue.withValues(alpha: .6),
    );
    canvas.drawCircle(
      const Offset(120, 24),
      2,
      Paint()..color = AppColors.homeBlue.withValues(alpha: .8),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InterviewSchedulePainter oldDelegate) => false;
}
