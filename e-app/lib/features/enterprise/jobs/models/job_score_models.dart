import 'job_detail_view_data.dart';

/// 成绩构成中的单个分类（AI 评分 / 笔试 / 面试 / 实操）。
class JobScoreCategory {
  const JobScoreCategory({
    required this.category,
    required this.label,
    this.score,
    this.completed = 0,
    this.total = 0,
  });

  factory JobScoreCategory.fromJson(Map<String, dynamic> json) =>
      JobScoreCategory(
        category: '${json['category'] ?? ''}',
        label: jobValue(json['label'], fallback: '成绩'),
        score: jobScore(json['score']),
        completed: int.tryParse('${json['completed'] ?? 0}') ?? 0,
        total: int.tryParse('${json['total'] ?? 0}') ?? 0,
      );

  final String category;
  final String label;
  final num? score;
  final int completed;
  final int total;

  bool get pending => completed == 0;
  bool get multiRound => total > 1;
  String get countLabel {
    if (!multiRound) return pending ? '待完成' : '';
    if (pending) return '0/$total次待完成';
    if (completed >= total) return '$total次';
    return '$completed/$total次';
  }
}

/// 单个流程阶段的成绩与权重。
class JobScoreBreakdownItem {
  const JobScoreBreakdownItem({
    required this.key,
    required this.name,
    required this.categoryLabel,
    required this.weight,
    required this.completed,
    this.score,
    this.weighted,
  });

  factory JobScoreBreakdownItem.fromJson(Map<String, dynamic> json) =>
      JobScoreBreakdownItem(
        key: '${json['key'] ?? ''}',
        name: jobValue(json['name'], fallback: '评分阶段'),
        categoryLabel: jobValue(json['categoryLabel'], fallback: '阶段'),
        weight: jobScore(json['weight']) ?? 0,
        completed: json['completed'] == true,
        score: jobScore(json['score']),
        weighted: jobScore(json['weighted']),
      );

  final String key;
  final String name;
  final String categoryLabel;
  final num weight;
  final bool completed;
  final num? score;
  final num? weighted;
}

/// 综合分与构成，未完成阶段按已完成权重重新归一。
class JobCompositeScore {
  const JobCompositeScore({
    required this.finalScore,
    required this.completedParts,
    required this.totalParts,
    required this.completedWeight,
    required this.weightedScore,
    required this.categories,
    required this.breakdown,
  });

  factory JobCompositeScore.fromCandidate(Map<String, dynamic> candidate) {
    final aiScore = jobScore(candidate['aiScore']);
    final rawSummary = candidate['scoreSummary'];
    final rawBreakdown = candidate['scoreBreakdown'];
    var categories = rawSummary is List
        ? rawSummary
              .whereType<Map>()
              .map(
                (row) =>
                    JobScoreCategory.fromJson(Map<String, dynamic>.from(row)),
              )
              .toList(growable: false)
        : const <JobScoreCategory>[];
    // 旧后端/仅 AI 初筛：至少展示 AI 一项，避免成绩构成整块消失
    if (categories.isEmpty && aiScore != null) {
      categories = [
        JobScoreCategory(
          category: 'ai',
          label: 'AI 评分',
          score: aiScore,
          completed: 1,
          total: 1,
        ),
      ];
    }
    final breakdown = rawBreakdown is List
        ? rawBreakdown
              .whereType<Map>()
              .map(
                (row) => JobScoreBreakdownItem.fromJson(
                  Map<String, dynamic>.from(row),
                ),
              )
              .toList(growable: false)
        : const <JobScoreBreakdownItem>[];
    final resolvedBreakdown = breakdown.isEmpty && aiScore != null
        ? [
            JobScoreBreakdownItem(
              key: 'ai',
              name: 'AI 初筛',
              categoryLabel: 'AI评分',
              weight: 100,
              completed: true,
              score: aiScore,
              weighted: aiScore,
            ),
          ]
        : breakdown;
    final total = int.tryParse('${candidate['scoreTotalParts'] ?? 0}') ?? 0;
    final completed =
        int.tryParse('${candidate['scoreCompletedParts'] ?? 0}') ?? 0;
    final finalScore =
        jobScore(candidate['finalScore']) ??
        (resolvedBreakdown.length == 1 ? aiScore : null);
    final completedWeight =
        jobScore(candidate['completedWeight']) ??
        (resolvedBreakdown.isNotEmpty ? 100 : 0);
    final weightedScore =
        jobScore(candidate['weightedScore']) ??
        (resolvedBreakdown.length == 1 ? aiScore ?? 0 : 0);
    return JobCompositeScore(
      finalScore: finalScore,
      completedParts: total > 0
          ? completed
          : categories.fold(0, (sum, row) => sum + row.completed),
      totalParts: total > 0 ? total : categories.length,
      completedWeight: completedWeight,
      weightedScore: weightedScore,
      categories: categories,
      breakdown: resolvedBreakdown,
    );
  }

  final num? finalScore;
  final int completedParts;
  final int totalParts;
  final num completedWeight;
  final num weightedScore;
  final List<JobScoreCategory> categories;
  final List<JobScoreBreakdownItem> breakdown;

  bool get hasData => finalScore != null || breakdown.isNotEmpty;
  bool get complete => totalParts > 0 && completedParts >= totalParts;
  String get progressLabel =>
      totalParts == 0 ? '待配置流程' : '$completedParts/$totalParts 项';
  String get formulaLabel {
    if (weightedScore <= 0) return '';
    if (completedWeight <= 0) return '';
    if (completedWeight >= 99.9) return '';
    return '${_trim(weightedScore)} ÷ ${_trim(completedWeight)}% = ${_trim(finalScore ?? 0)}';
  }

  String _trim(num value) {
    final text = value.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }
}
