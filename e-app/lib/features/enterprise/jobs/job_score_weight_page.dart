import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../../../widgets/module_page_app_bar.dart';
import '../../../../widgets/page_states.dart';
import 'data/job_detail_data_source.dart';
import 'models/job_detail_view_data.dart';

/// 综合分权重：AI 初筛与招聘流程中的每次笔试/面试/实操分别配置。
class JobScoreWeightPage extends StatefulWidget {
  const JobScoreWeightPage({
    super.key,
    required this.positionId,
    this.source = const JobDetailDataSource(),
  });

  final int positionId;
  final JobDetailDataSource source;

  @override
  State<JobScoreWeightPage> createState() => _JobScoreWeightPageState();
}

class _WeightDraft {
  _WeightDraft({
    required this.key,
    required this.name,
    required this.category,
    required this.categoryLabel,
    required this.type,
    required this.weight,
    required this.stageId,
  });

  factory _WeightDraft.fromJson(Map<String, dynamic> json) => _WeightDraft(
    key: jobValue(json['key'], fallback: ''),
    name: jobValue(json['name'], fallback: '评分阶段'),
    category: jobValue(json['category'], fallback: 'stage'),
    categoryLabel: jobValue(json['categoryLabel'], fallback: '阶段'),
    type: int.tryParse('${json['type'] ?? 0}') ?? 0,
    weight: jobScore(json['weight'])?.round() ?? 0,
    stageId: jobPositiveId(json['stageId']),
  );

  final String key;
  final String name;
  final String category;
  final String categoryLabel;
  final int type;
  final int? stageId;
  int weight;
}

class _JobScoreWeightPageState extends State<JobScoreWeightPage> {
  List<_WeightDraft> _items = const [];
  Map<String, int> _defaults = const {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  int get _total => _items.fold(0, (sum, item) => sum + item.weight);
  bool get _valid =>
      _items.isNotEmpty &&
      _items.every((item) => item.weight >= 0 && item.weight <= 100) &&
      _total == 100;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.source.loadScoreWeights(widget.positionId);
      final rows = (data['items'] as List?) ?? const [];
      final items = rows
          .whereType<Map>()
          .map((row) => _WeightDraft.fromJson(Map<String, dynamic>.from(row)))
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _items = items;
        _defaults = {for (final item in items) item.key: item.weight};
      });
    } catch (error) {
      if (!mounted) return;
      final raw = jobDetailError(error);
      setState(
        () => _error = raw.contains('No static resource') || raw.contains('404')
            ? '服务器尚未部署综合分权重接口，请先更新后端'
            : raw.contains('t_pos_score_weight') ||
                  raw.contains("doesn't exist") ||
                  raw.contains('Unknown table')
            ? '数据库尚未执行综合分权重迁移，请先执行迁移脚本'
            : raw,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _restoreDefaults() {
    setState(() {
      for (final item in _items) {
        item.weight = _defaults[item.key] ?? item.weight;
      }
    });
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.source.saveScoreWeights(widget.positionId, [
        for (final item in _items) {'key': item.key, 'weight': item.weight},
      ]);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(jobDetailError(error))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Color _categoryColor(String category) => switch (category) {
    'ai' => AppColors.interactive,
    'exam' => const Color(0xFF14B8A6),
    'interview' => const Color(0xFFF97316),
    _ => const Color(0xFF8B5CF6),
  };

  IconData _categoryIcon(String category) => switch (category) {
    'ai' => Icons.psychology_outlined,
    'exam' => Icons.fact_check_outlined,
    'interview' => Icons.forum_outlined,
    _ => Icons.build_outlined,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.canvas,
    appBar: ModulePageAppBar(
      title: '综合分权重',
      backKey: const Key('score-weight-back'),
      actions: [
        TextButton(
          key: const Key('score-weight-default'),
          onPressed: _loading || _saving ? null : _restoreDefaults,
          child: const Text('恢复默认'),
        ),
      ],
    ),
    body: _body(),
  );

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return PageMessage(
        icon: Icons.cloud_off_outlined,
        title: '权重加载失败',
        message: _error!,
        actionLabel: '重试',
        onAction: _load,
      );
    }
    if (_items.isEmpty) {
      return PageMessage(
        icon: Icons.tune,
        title: '暂无可配置阶段',
        message: '请先在招聘流程中添加笔试、面试或实操阶段',
        actionLabel: '刷新',
        onAction: _load,
      );
    }
    final groups = <String, List<_WeightDraft>>{};
    for (final item in _items) {
      groups.putIfAbsent(item.category, () => []).add(item);
    }
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            children: [
              _summaryCard(),
              const SizedBox(height: 12),
              for (final entry in groups.entries) ...[
                _groupCard(entry.key, entry.value),
                const SizedBox(height: 12),
              ],
              _notice(),
            ],
          ),
        ),
        SafeArea(top: false, child: _saveBar()),
      ],
    );
  }

  Widget _summaryCard() => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '按阶段分配权重',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '当前流程共 ${_items.length} 个评分项',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        Container(
          key: const Key('score-weight-total'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: _total == 100 ? const Color(0xFF16A34A) : AppColors.warning,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '合计 $_total%',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _groupCard(String category, List<_WeightDraft> items) {
    final subtitle = items.length;
    final total = items.fold(0, (sum, item) => sum + item.weight);
    final color = _categoryColor(category);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(_categoryIcon(category), color: color, size: 22),
              const SizedBox(width: 8),
              Text(
                items.first.categoryLabel,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle > 1) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$subtitle 个阶段',
                    style: TextStyle(color: color, fontSize: 11.5),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                '小计 $total%',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final item in items) _weightRow(item, color),
        ],
      ),
    );
  }

  Widget _weightRow(_WeightDraft item, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${item.weight}%',
              key: ValueKey('score-weight-value-${item.key}'),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 6,
            activeTrackColor: color,
            inactiveTrackColor: const Color(0xFFE8EDF5),
            thumbColor: Colors.white,
            overlayColor: color.withValues(alpha: .12),
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 10,
              elevation: 2,
            ),
          ),
          child: Slider(
            key: ValueKey('score-weight-slider-${item.key}'),
            value: item.weight.toDouble(),
            min: 0,
            max: 100,
            divisions: 20,
            label: '${item.weight}%',
            onChanged: (value) => setState(() => item.weight = value.round()),
          ),
        ),
      ],
    ),
  );

  Widget _notice() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.primarySoft.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.interactive.withValues(alpha: .18)),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.campaign_outlined, size: 19, color: AppColors.interactive),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            '新增或删除阶段时，权重会按原比例自动重新分配；未完成阶段不按 0 分计算，只按已完成阶段权重折算。',
            style: TextStyle(
              height: 1.45,
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _saveBar() => Container(
    color: AppColors.canvas,
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton(
        key: const Key('score-weight-save'),
        onPressed: _valid && !_saving ? _save : null,
        child: _saving
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(_total == 100 ? '保存设置' : '合计需为 100%（当前 $_total%）'),
      ),
    ),
  );
}
