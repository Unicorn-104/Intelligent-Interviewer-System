import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../../../widgets/module_page_app_bar.dart';
import '../../../../widgets/page_states.dart';
import 'data/job_detail_data_source.dart';
import 'models/job_detail_view_data.dart';

/// 阶段通过分：AI 初筛与招聘流程中的每次笔试/面试/实操分别配置。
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

class _PassDraft {
  _PassDraft({
    required this.key,
    required this.name,
    required this.category,
    required this.categoryLabel,
    required this.type,
    required this.passScore,
    required this.defaultPassScore,
    required this.stageId,
  });

  factory _PassDraft.fromJson(Map<String, dynamic> json) {
    final passScore =
        (jobScore(json['passScore']) ?? jobScore(json['weight']) ?? 60)
            .round()
            .clamp(0, 100);
    final defaultPassScore = (jobScore(json['defaultPassScore']) ?? passScore)
        .round()
        .clamp(0, 100);
    return _PassDraft(
      key: jobValue(json['key'], fallback: ''),
      name: jobValue(json['name'], fallback: '评分阶段'),
      category: jobValue(json['category'], fallback: 'stage'),
      categoryLabel: jobValue(json['categoryLabel'], fallback: '阶段'),
      type: int.tryParse('${json['type'] ?? 0}') ?? 0,
      passScore: passScore,
      defaultPassScore: defaultPassScore,
      stageId: jobPositiveId(json['stageId']),
    );
  }

  final String key;
  final String name;
  final String category;
  final String categoryLabel;
  final int type;
  final int? stageId;
  int passScore;
  final int defaultPassScore;
}

class _JobScoreWeightPageState extends State<JobScoreWeightPage> {
  List<_PassDraft> _items = const [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _valid =>
      _items.isNotEmpty &&
      _items.every((item) => item.passScore >= 0 && item.passScore <= 100);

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
          .map((row) => _PassDraft.fromJson(Map<String, dynamic>.from(row)))
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _items = items;
      });
    } catch (error) {
      if (!mounted) return;
      final raw = jobDetailError(error);
      setState(
        () => _error = raw.contains('No static resource') || raw.contains('404')
            ? '服务器尚未部署阶段通过分接口，请先更新后端'
            : raw.contains('t_pos_score_weight') ||
                  raw.contains("doesn't exist") ||
                  raw.contains('Unknown table')
            ? '数据库尚未执行阶段通过分配置迁移，请先执行迁移脚本'
            : raw,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _restoreDefaults() {
    setState(() {
      for (final item in _items) {
        item.passScore = item.defaultPassScore;
      }
    });
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.source.saveScoreWeights(widget.positionId, [
        for (final item in _items)
          {'key': item.key, 'passScore': item.passScore},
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
      title: '通过分设置',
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
        title: '通过分加载失败',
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
    final groups = <String, List<_PassDraft>>{};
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
                '各阶段独立通过比例',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '当前流程共 ${_items.length} 个判定项，均按百分比判定',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text(
            '按百分比',
            style: TextStyle(
              color: AppColors.interactive,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _groupCard(String category, List<_PassDraft> items) {
    final subtitle = items.length;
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
            ],
          ),
          const SizedBox(height: 6),
          for (final item in items) _passRow(item, color),
        ],
      ),
    );
  }

  Widget _passRow(_PassDraft item, Color color) => Padding(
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
              '${item.passScore}%',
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
            value: item.passScore.toDouble(),
            min: 0,
            max: 100,
            divisions: 100,
            label: '${item.passScore}%',
            onChanged: (value) =>
                setState(() => item.passScore = value.round()),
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
            '这里配置的是通过比例（%），不是固定分数。笔试通过分 = 试卷总分 × 比例，AI 评分和面试按 100 分制折算；达到通过分进入下一阶段，未达到自动淘汰。0% 表示所有候选人都通过该阶段。',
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
            : const Text('保存通过比例'),
      ),
    ),
  );
}
