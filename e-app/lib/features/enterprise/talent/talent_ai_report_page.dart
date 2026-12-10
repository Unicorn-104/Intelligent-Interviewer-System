import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import 'data/talent_detail_data_source.dart';
import 'models/talent_detail_view_data.dart';
import 'widgets/talent_match_analysis_section.dart';
import 'widgets/talent_recommendation_section.dart';

/// 候选人卡片「AI初筛」节点的评分报告。
///
/// 只承载原候选人详情顶部的 AI 分析结果与推荐理由，避免 AI 报告和候选人
/// 基础资料混在同一页面；真实阶段报告仍由流程节点自己的报告页处理。
class TalentAiReportPage extends StatefulWidget {
  const TalentAiReportPage({
    super.key,
    required this.talent,
    required this.source,
    this.jobContext,
  });

  final Map<String, dynamic> talent;
  final TalentDetailDataSource source;
  final TalentJobContext? jobContext;

  @override
  State<TalentAiReportPage> createState() => _TalentAiReportPageState();
}

class _TalentAiReportPageState extends State<TalentAiReportPage> {
  final _detail = TalentSectionState<Map<String, dynamic>>();
  final _match = TalentSectionState<TalentMatchData>();
  final _report = TalentSectionState<Map<String, dynamic>>();

  int? get _id => talentId(widget.talent['talentId']);

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _load<T>(
    TalentSectionState<T> section,
    Future<T?> Function(int) fetch,
  ) async {
    final request = ++section.request;
    setState(() {
      section.loading = true;
      section.error = null;
    });
    try {
      final id = _id;
      if (id == null) throw const FormatException('候选人数据缺少 ID');
      final data = await fetch(id);
      if (!mounted || request != section.request) return;
      setState(() => section.data = data);
    } catch (error) {
      if (mounted && request == section.request) {
        setState(() => section.error = talentError(error));
      }
    } finally {
      if (mounted && request == section.request) {
        setState(() => section.loading = false);
      }
    }
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadDetail(), _loadMatchOrReport()]);
  }

  Future<void> _loadDetail() => _load(_detail, widget.source.loadDetail);

  Future<void> _loadMatchOrReport() {
    final job = widget.jobContext;
    return job == null
        ? _load(_report, widget.source.loadReport)
        : _load(_match, (id) => widget.source.loadMatch(id, job));
  }

  Future<void> _loadMatch() async {
    final job = widget.jobContext;
    if (job == null) return;
    await _load(_match, (id) => widget.source.loadMatch(id, job));
  }

  Future<void> _loadReport() => _load(_report, widget.source.loadReport);

  @override
  Widget build(BuildContext context) {
    final name = talentText(widget.talent['name'], '候选人');
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '$name · AI评分报告',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            TalentSectionFrame(
              key: const Key('talent-ai-analysis-card'),
              title: 'AI分析结果',
              ai: true,
              onRetry: _loadAll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TalentMatchAnalysisSection(
                    detail: _detail,
                    match: _match,
                    fallbackReport: _report,
                    job: widget.jobContext,
                    onDetailRetry: _loadDetail,
                    onMatchRetry: _loadMatch,
                    embedded: true,
                  ),
                  const Divider(
                    height: 24,
                    thickness: 1,
                    color: AppColors.hairline,
                  ),
                  TalentRecommendationSection(
                    state: widget.jobContext == null
                        ? _report
                        : TalentSectionState<Map<String, dynamic>>(
                            data: _match.data?.result,
                            error: _match.error,
                            loading: _match.loading,
                          ),
                    onRetry: widget.jobContext == null
                        ? _loadReport
                        : _loadMatch,
                    embedded: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
