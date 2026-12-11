import 'package:flutter/material.dart';

import '../../../api/pass_score_defaults_api.dart';
import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/module_page_app_bar.dart';
import '../../../widgets/page_states.dart';

typedef PassScoreDefaultsLoader = Future<PassScoreDefaults> Function();
typedef PassScoreDefaultsSaver = Future<PassScoreDefaults> Function(
  PassScoreDefaults defaults,
);

/// 企业级默认通过比例，AI 评分、笔试、面试三项共用一个页面。
class PassScoreDefaultsPage extends StatefulWidget {
  const PassScoreDefaultsPage({super.key, this.load, this.save});

  final PassScoreDefaultsLoader? load;
  final PassScoreDefaultsSaver? save;

  @override
  State<PassScoreDefaultsPage> createState() => _PassScoreDefaultsPageState();
}

class _PassScoreDefaultsPageState extends State<PassScoreDefaultsPage> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  int _ai = 30;
  int _exam = 70;
  int _interview = 70;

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
      final defaults = await (widget.load ?? getPassScoreDefaults)();
      if (!mounted) return;
      setState(() {
        _ai = defaults.ai;
        _exam = defaults.exam;
        _interview = defaults.interview;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _errorText(error, '默认比例加载失败'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await (widget.save ?? updatePassScoreDefaults)(
        PassScoreDefaults(ai: _ai, exam: _exam, interview: _interview),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_errorText(error, '保存失败，请重试'))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const ModulePageAppBar(title: '通过分默认比例'),
      body: Column(
        children: [
          Expanded(child: _body()),
          _saveBar(),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const PageLoading();
    if (_error != null) {
      return PageMessage(
        icon: Icons.cloud_off_outlined,
        title: '默认比例加载失败',
        message: _error!,
        actionLabel: '重试',
        onAction: _load,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.restart_alt_rounded,
                size: 18,
                color: AppColors.interactive,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '岗位通过分设置中的「恢复默认」会使用这里的比例，已保存的岗位比例不会被改动。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _sectionLabel('默认通过比例'),
        const SizedBox(height: 8),
        _sliderCard(
          key: const Key('pass-default-ai'),
          icon: Icons.auto_awesome_rounded,
          title: 'AI 评分',
          subtitle: 'AI 初筛达到该比例后进入招聘流程',
          value: _ai,
          valueKey: const Key('pass-default-ai-value'),
          sliderKey: const Key('pass-default-ai-slider'),
          onChanged: (value) => setState(() => _ai = value),
        ),
        const SizedBox(height: 10),
        _sliderCard(
          key: const Key('pass-default-exam'),
          icon: Icons.edit_note_rounded,
          title: '笔试',
          subtitle: '每轮笔试按该比例换算合格分',
          value: _exam,
          valueKey: const Key('pass-default-exam-value'),
          sliderKey: const Key('pass-default-exam-slider'),
          onChanged: (value) => setState(() => _exam = value),
        ),
        const SizedBox(height: 10),
        _sliderCard(
          key: const Key('pass-default-interview'),
          icon: Icons.record_voice_over_outlined,
          title: '面试',
          subtitle: '每轮面试达到该比例后进入下一阶段',
          value: _interview,
          valueKey: const Key('pass-default-interview-value'),
          sliderKey: const Key('pass-default-interview-slider'),
          onChanged: (value) => setState(() => _interview = value),
        ),
        const SizedBox(height: 12),
        const Text(
          '实操等其他阶段继续使用阶段自身设置的合格分数线。',
          style: TextStyle(
            fontSize: 11,
            height: 1.4,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _sliderCard({
    required Key key,
    required IconData icon,
    required String title,
    required String subtitle,
    required int value,
    required Key valueKey,
    required Key sliderKey,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: AppColors.interactive),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$value%',
                key: valueKey,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.brand,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.interactive,
              inactiveTrackColor: AppColors.hairline,
              thumbColor: Colors.white,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 8,
                elevation: 1.5,
              ),
              trackHeight: 3,
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: Slider(
              key: sliderKey,
              min: 1,
              max: 100,
              divisions: 99,
              value: value.toDouble(),
              label: '$value%',
              onChanged: _saving ? null : (next) => onChanged(next.round()),
            ),
          ),
          Row(
            children: [
              const Text(
                '1%',
                style: TextStyle(fontSize: 10, color: AppColors.textMuted),
              ),
              const Spacer(),
              const Text(
                '100%',
                style: TextStyle(fontSize: 10, color: AppColors.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _saveBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 46,
        child: FilledButton(
          key: const Key('pass-default-save'),
          onPressed: _loading || _error != null || _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('保存默认比例'),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.brand,
      ),
    ),
  );

  static String _errorText(Object error, String fallback) {
    if (error is ApiException) {
      if (error.message.contains('No static resource') ||
          error.message.contains('404')) {
        return '服务器尚未部署默认比例配置接口，请先更新后端';
      }
      return error.message;
    }
    return fallback;
  }
}
