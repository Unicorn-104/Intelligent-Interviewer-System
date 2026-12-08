import 'dart:async';

import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/module_page_app_bar.dart';
import '../../../widgets/page_states.dart';
import '../../../widgets/skeleton_list.dart';
import 'data/reschedule_review_data_source.dart';
import 'interviewer_reschedule_page.dart';

class RescheduleReviewPage extends StatefulWidget {
  const RescheduleReviewPage({super.key, this.source, this.initialRequestId});

  final RescheduleReviewDataSource? source;
  final int? initialRequestId;

  @override
  State<RescheduleReviewPage> createState() => _RescheduleReviewPageState();
}

class _RescheduleReviewPageState extends State<RescheduleReviewPage> {
  late final _source = widget.source ?? RescheduleReviewDataSource();
  final _records = <RescheduleRequest>[];
  bool _loading = true, _moreLoading = false;
  int _filter = 0, _nextPage = 1, _total = 0, _pendingCount = 0;
  int _loadSerial = 0;
  int? _reviewing;
  String? _error, _moreError;
  final _uncertain = <int>{};
  final _restorable = <int>{};
  final _reviewErrors = <int, String>{};

  @override
  void initState() {
    super.initState();
    final id = widget.initialRequestId;
    if (id == null) {
      _load();
    } else {
      _loadSpecific(id);
    }
  }

  String? get _status => switch (_filter) {
    1 => 'pending',
    2 => 'approved',
    3 => 'rejected',
    _ => null,
  };

  String get _emptyTitle => switch (_filter) {
    1 => '暂无待审批申请',
    2 => '暂无已同意记录',
    3 => '暂无已拒绝记录',
    _ => '暂无改期申请',
  };

  Future<void> _loadSpecific(int id) async {
    final serial = ++_loadSerial;
    setState(() {
      _loading = true;
      _error = null;
      _filter = 0;
      _records.clear();
      _total = 0;
      _nextPage = 1;
    });
    unawaited(_refreshPending(serial));
    try {
      final row = RescheduleRequest.fromJson(await _source.detail(id));
      if (!row.isCandidate) {
        throw const FormatException('该记录不是候选人改期申请');
      }
      if (!mounted || serial != _loadSerial) return;
      setState(() {
        _records
          ..clear()
          ..add(row);
        _total = 1;
        _nextPage = 1;
      });
    } catch (error) {
      if (mounted && serial == _loadSerial) {
        setState(() => _error = RescheduleReviewDataSource.errorMessage(error));
      }
    } finally {
      if (mounted && serial == _loadSerial) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _load({bool more = false}) async {
    if (_reviewing != null ||
        (more && (_moreLoading || _loading || _records.length >= _total))) {
      return;
    }
    final serial = ++_loadSerial;
    final status = _status;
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
    unawaited(_refreshPending(serial));
    try {
      final result = await _source.load(
        status: status,
        source: 'candidate',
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

  Future<void> _refreshPending(int serial) async {
    try {
      final pending = await _source.pendingCount();
      if (!mounted || serial != _loadSerial) return;
      setState(() => _pendingCount = pending);
    } catch (_) {
      // 列表可用时，角标接口暂时失败不阻断审批记录展示。
    }
  }

  void _selectFilter(int value) {
    if (_filter == value || _reviewing != null) return;
    setState(() {
      _filter = value;
      _records.clear();
      _total = 0;
      _nextPage = 1;
      _error = null;
      _moreError = null;
    });
    _load();
  }

  Future<void> _openInterviewerChanges() => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => InterviewerReschedulePage(source: _source),
    ),
  );

  Future<void> _audit(RescheduleRequest row, String decision) async {
    if (_reviewing != null) return;
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _ReviewDialog(row: row, decision: decision),
    );
    if (!mounted || note == null) return;
    setState(() => _reviewing = row.id);
    try {
      await _source.review(row.id, decision, note: note);
      if (!mounted) return;
      setState(() => _reviewing = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(decision == 'approved' ? '已同意改期申请' : '申请已驳回，原面试安排不变'),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) {
        setState(
          () => _reviewErrors[row.id] =
              '审批结果待核对：${RescheduleReviewDataSource.errorMessage(error)}',
        );
        _uncertain.add(row.id);
        _restorable.remove(row.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(RescheduleReviewDataSource.errorMessage(error)),
          ),
        );
      }
    } finally {
      if (mounted && _reviewing != null) {
        setState(() => _reviewing = null);
      }
    }
  }

  Future<void> _verify(RescheduleRequest row) async {
    try {
      final detail = await _source.detail(row.id);
      final latest = RescheduleRequest.fromJson(detail);
      if (!mounted) return;
      if (latest.status != 'pending') {
        _uncertain.remove(row.id);
        _restorable.remove(row.id);
        _reviewErrors.remove(row.id);
        await _load();
        return;
      }
      setState(() {
        _restorable.add(row.id);
        _reviewErrors[row.id] = '服务端确认申请仍待审批，可人工核对后恢复操作';
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _reviewErrors[row.id] = RescheduleReviewDataSource.errorMessage(
            error,
          ),
        );
      }
    }
  }

  Future<void> _restore(RescheduleRequest row) async {
    if (!_restorable.contains(row.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('已核对，恢复操作'),
        content: const Text('确认已在企业后台人工核对该申请？恢复后可重新同意或拒绝。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('reschedule-review-restore-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('已核对，恢复操作'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _uncertain.remove(row.id);
      _restorable.remove(row.id);
      _reviewErrors.remove(row.id);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: ModulePageAppBar(
      title: '改期审批',
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: OutlinedButton.icon(
            key: const Key('reschedule-review-interviewer-entry'),
            onPressed: _openInterviewerChanges,
            icon: const Icon(Icons.person_outline_rounded, size: 16),
            label: const Text('面试官发起'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.interactive,
              backgroundColor: AppColors.primarySoft.withValues(alpha: .55),
              side: BorderSide(
                color: AppColors.interactive.withValues(alpha: .22),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: const StadiumBorder(),
            ),
          ),
        ),
      ],
    ),
    body: Column(
      children: [
        _filters(),
        Expanded(child: _body()),
      ],
    ),
  );

  Widget _filters() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
    child: Row(
      children: [
        for (final (index, label) in const [
          (0, '全部'),
          (1, '待审批'),
          (2, '已同意'),
          (3, '已拒绝'),
        ])
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _FilterPill(
              key: ValueKey('reschedule-review-filter-$index'),
              label: label,
              selected: _filter == index,
              badge: index == 1 ? _pendingCount : null,
              onTap: _reviewing != null ? null : () => _selectFilter(index),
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
        title: '改期申请加载失败',
        message: _error!,
        actionLabel: '重试',
        onAction: () => _load(),
      );
    }
    final rows = _records;
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView.separated(
        key: const Key('reschedule-review-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: rows.isEmpty ? 1 : rows.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (rows.isEmpty) {
            return SizedBox(
              height: 360,
              child: PageMessage(
                icon: Icons.event_available_outlined,
                title: _emptyTitle,
                message: '候选人提交的改期申请会显示在这里',
              ),
            );
          }
          if (index == rows.length) {
            if (_records.length < _total) {
              return OutlinedButton(
                key: const Key('reschedule-review-more'),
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
          return _RecordCard(
            row: row,
            busy: _reviewing != null,
            uncertain: _uncertain.contains(row.id),
            canRestore: _restorable.contains(row.id),
            error: _reviewErrors[row.id],
            onAudit: (decision) => _audit(row, decision),
            onVerify: () => _verify(row),
            onRestore: () => _restore(row),
          );
        },
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final String label;
  final bool selected;
  final int? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Material(
        color: selected ? AppColors.interactive : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppColors.interactive : AppColors.hairline,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.interactive,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
      if (badge != null && badge! > 0)
        Positioned(
          top: -5,
          right: -3,
          child: Container(
            key: const Key('reschedule-review-pending-badge'),
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.red,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$badge',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ),
        ),
    ],
  );
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog({required this.row, required this.decision});

  final RescheduleRequest row;
  final String decision;

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final approve = widget.decision == 'approved';
    return AlertDialog(
      scrollable: true,
      title: Text(approve ? '同意改期申请' : '拒绝改期申请'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.row.candidateName} · ${widget.row.positionName}'),
          const SizedBox(height: 8),
          Text('新时间：${widget.row.newStart} - ${widget.row.newEnd}'),
          const SizedBox(height: 12),
          TextField(
            key: const Key('reschedule-review-note'),
            controller: _note,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: approve ? '审批说明（选填）' : '拒绝原因（必填）',
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('reschedule-review-confirm'),
          onPressed: () {
            if (!approve && _note.text.trim().isEmpty) {
              setState(() => _error = '请填写驳回说明');
              return;
            }
            Navigator.pop(context, _note.text.trim());
          },
          child: Text(approve ? '确认同意' : '确认拒绝'),
        ),
      ],
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.row,
    required this.busy,
    required this.uncertain,
    required this.canRestore,
    required this.onAudit,
    required this.onVerify,
    required this.onRestore,
    this.error,
  });

  final RescheduleRequest row;
  final bool busy;
  final bool uncertain;
  final bool canRestore;
  final String? error;
  final ValueChanged<String> onAudit;
  final VoidCallback onVerify;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final pending = row.status == 'pending';
    final statusColor = switch (row.status) {
      'approved' => AppColors.green,
      'rejected' => AppColors.red,
      _ => AppColors.orange,
    };
    final statusLabel = switch (row.status) {
      'approved' => '已同意',
      'rejected' => '已拒绝',
      _ => '待审批',
    };
    final initial = row.candidateName.isEmpty
        ? '候'
        : String.fromCharCode(row.candidateName.runes.first);
    return Container(
      key: ValueKey('reschedule-review-card-${row.id}'),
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
            crossAxisAlignment: CrossAxisAlignment.start,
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
                        _Tag(
                          text: statusLabel,
                          color: statusColor,
                          filled: true,
                        ),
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
              '候选人说明：${row.reason}',
              style: const TextStyle(fontSize: 13, color: AppColors.body),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '提交于 ${row.requestedAt} · 面试官：${row.interviewerName}',
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          if (row.reviewNote?.isNotEmpty == true) ...[
            const SizedBox(height: 5),
            Text(
              '审批说明：${row.reviewNote}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
          if (pending && uncertain) ...[
            const SizedBox(height: 12),
            if (error != null)
              Text(
                error!,
                style: const TextStyle(color: AppColors.red, fontSize: 12),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: ValueKey('reschedule-review-check-${row.id}'),
              onPressed: busy ? null : onVerify,
              child: const Text('刷新核对状态'),
            ),
            TextButton(
              key: ValueKey('reschedule-review-restore-${row.id}'),
              onPressed: busy || !canRestore ? null : onRestore,
              child: const Text('人工核对后恢复操作'),
            ),
          ] else if (pending) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: ValueKey('reschedule-review-reject-${row.id}'),
                    onPressed: busy ? null : () => onAudit('rejected'),
                    child: const Text('拒绝'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: ValueKey('reschedule-review-approve-${row.id}'),
                    onPressed: busy ? null : () => onAudit('approved'),
                    child: const Text('同意'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color, this.filled = false});

  final String text;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: filled ? color.withValues(alpha: .13) : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      border: filled ? null : Border.all(color: color.withValues(alpha: .45)),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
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
