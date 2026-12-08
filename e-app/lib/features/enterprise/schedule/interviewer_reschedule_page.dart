import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
import 'data/reschedule_review_data_source.dart';
import 'interview_appointment_detail_page.dart';

class InterviewerReschedulePage extends StatefulWidget {
  const InterviewerReschedulePage({super.key, this.source});

  final RescheduleReviewDataSource? source;

  @override
  State<InterviewerReschedulePage> createState() =>
      _InterviewerReschedulePageState();
}

class _InterviewerReschedulePageState extends State<InterviewerReschedulePage> {
  late final _source = widget.source ?? RescheduleReviewDataSource();
  final _records = <RescheduleRequest>[];
  bool _loading = true, _moreLoading = false;
  int _nextPage = 1, _total = 0, _loadSerial = 0;
  String? _error, _moreError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_moreLoading || _loading || _records.length >= _total)) return;
    final serial = ++_loadSerial;
    setState(() {
      _error = null;
      _moreError = null;
      if (more) {
        _moreLoading = true;
      } else {
        _loading = true;
        _moreLoading = false;
      }
    });
    try {
      final result = await _source.load(
        source: 'interviewer',
        page: more ? _nextPage : 1,
      );
      if (!mounted || serial != _loadSerial) return;
      setState(() {
        if (!more) _records.clear();
        for (final row in result.rows) {
          _records.removeWhere((old) => old.id == row.id);
          _records.add(row);
        }
        _total = result.total;
        _nextPage = (more ? _nextPage : 1) + 1;
      });
    } catch (error) {
      if (!mounted || serial != _loadSerial) return;
      setState(() {
        if (more) {
          _moreError = RescheduleReviewDataSource.errorMessage(error);
        } else {
          _error = RescheduleReviewDataSource.errorMessage(error);
        }
      });
    } finally {
      if (mounted && serial == _loadSerial) {
        setState(() {
          _loading = false;
          _moreLoading = false;
        });
      }
    }
  }

  void _openDetail(RescheduleRequest row) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => InterviewAppointmentDetailPage(
        appointment: {
          'appointmentId': row.appointmentId,
          'positionTitle': row.positionName,
          'candidateName': row.candidateName,
          'interviewerName': row.interviewerName,
          'startTime': row.newStart,
          'endTime': row.newEnd,
          'status': '已改期',
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(centerTitle: false, title: const Text('面试官发起的改期')),
    body: Column(
      children: [
        _infoBar(),
        Expanded(child: _body()),
      ],
    ),
  );

  Widget _infoBar() => Container(
    margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.primarySoft.withValues(alpha: .72),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.interactive.withValues(alpha: .12)),
    ),
    child: const Row(
      children: [
        Icon(
          Icons.info_outline_rounded,
          size: 18,
          color: AppColors.interactive,
        ),
        SizedBox(width: 7),
        Expanded(
          child: Text(
            '直接生效，仅查看变更记录',
            style: TextStyle(
              color: AppColors.interactive,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _body() {
    if (_loading) return const SkeletonList(rows: 4);
    if (_error != null) {
      return PageMessage(
        icon: Icons.cloud_off_outlined,
        title: '改期记录加载失败',
        message: _error!,
        actionLabel: '重试',
        onAction: () => _load(),
      );
    }
    final rows = _records;
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView.separated(
        key: const Key('interviewer-reschedule-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
        itemCount: rows.isEmpty ? 1 : rows.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (rows.isEmpty) {
            return const SizedBox(
              height: 360,
              child: PageMessage(
                icon: Icons.event_note_outlined,
                title: '暂无面试官发起的改期',
                message: '面试官直接调整面试时间后会显示在这里',
              ),
            );
          }
          if (index == rows.length) {
            if (_records.length < _total) {
              return OutlinedButton(
                key: const Key('interviewer-reschedule-more'),
                onPressed: _moreLoading ? null : () => _load(more: true),
                child: Text(_moreLoading ? '加载中…' : '加载更多'),
              );
            }
            return Center(
              child: Text(
                _moreError ?? '已加载全部记录',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            );
          }
          final row = rows[index];
          return _InterviewerRecordCard(
            row: row,
            onOpenDetail: () => _openDetail(row),
          );
        },
      ),
    );
  }
}

class _InterviewerRecordCard extends StatelessWidget {
  const _InterviewerRecordCard({required this.row, required this.onOpenDetail});

  final RescheduleRequest row;
  final VoidCallback onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final initial = row.candidateName.isEmpty
        ? '候'
        : String.fromCharCode(row.candidateName.runes.first);
    return Container(
      key: ValueKey('interviewer-reschedule-card-${row.id}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .035),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: AppColors.primarySoft,
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: AppColors.interactive,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            row.candidateName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const _StatusTag(),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      row.positionName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primarySoft.withValues(alpha: .55),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _TimeRow(
                  icon: Icons.history_rounded,
                  label: '原安排',
                  value: '${row.originalStart} - ${row.originalEnd}',
                ),
                const SizedBox(height: 8),
                _TimeRow(
                  icon: Icons.event_repeat_rounded,
                  label: '调整为',
                  value: '${row.newStart} - ${row.newEnd}',
                  highlight: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '变更说明：${row.changeNote}',
              style: const TextStyle(fontSize: 13, color: AppColors.body),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '发起人：${row.requesterName?.trim().isNotEmpty == true ? row.requesterName : '面试官'}（面试官） · ${row.requestedAt}',
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            key: ValueKey('interviewer-reschedule-detail-${row.id}'),
            onPressed: onOpenDetail,
            icon: const Icon(Icons.arrow_forward_ios_rounded, size: 11),
            iconAlignment: IconAlignment.end,
            label: const Text('查看面试详情'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.interactive,
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusTag extends StatelessWidget {
  const _StatusTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.green.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(7),
    ),
    child: const Text(
      '已生效',
      style: TextStyle(
        color: AppColors.green,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        icon,
        size: 18,
        color: highlight ? AppColors.interactive : AppColors.textMuted,
      ),
      const SizedBox(width: 8),
      SizedBox(
        width: 48,
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ),
      Expanded(
        child: Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: highlight ? AppColors.interactive : AppColors.ink,
          ),
        ),
      ),
    ],
  );
}
