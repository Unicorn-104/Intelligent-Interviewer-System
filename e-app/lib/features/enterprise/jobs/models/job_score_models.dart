import 'job_detail_view_data.dart';

String jobScoreText(num value) =>
    value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);

/// 单个阶段的得分、通过分与通过状态。
class JobStageScoreRow {
  const JobStageScoreRow({
    required this.key,
    required this.name,
    required this.category,
    required this.categoryLabel,
    this.stageId,
    this.type = 0,
    this.score,
    this.rawScore,
    this.scoreMax,
    this.passScore = 0,
    this.completed = false,
    this.passed = false,
    this.status = 'PENDING',
  });

  factory JobStageScoreRow.fromJson(
    Map<String, dynamic> json, {
    num? fallbackExamMax,
  }) {
    final category = '${json['category'] ?? ''}';
    final examLike = category == 'exam' || category == 'practice';
    final score = jobScore(json['score']);
    final scoreMax =
        jobScore(json['scoreMax']) ?? (examLike ? fallbackExamMax : null);
    var rawScore = jobScore(json['rawScore']);
    if (rawScore == null &&
        examLike &&
        score != null &&
        scoreMax != null &&
        scoreMax > 0) {
      rawScore = score * scoreMax / 100;
    }
    return JobStageScoreRow(
      key: '${json['key'] ?? ''}',
      name: jobValue(json['name'], fallback: '评分阶段'),
      category: category,
      categoryLabel: jobValue(json['categoryLabel'], fallback: '阶段'),
      stageId: jobPositiveId(json['stageId']),
      type: int.tryParse('${json['type'] ?? 0}') ?? 0,
      score: score,
      rawScore: rawScore,
      scoreMax: scoreMax,
      passScore: jobScore(json['passScore']) ?? 0,
      completed: json['completed'] == true || json['score'] != null,
      passed: json['passed'] == true,
      status: '${json['status'] ?? 'PENDING'}',
    );
  }

  final String key;
  final String name;
  final String category;
  final String categoryLabel;
  final int? stageId;
  final int type;

  /// 百分制得分，用于通过判定与阶段汇总。
  final num? score;

  /// 笔试卷面原始分；AI/面试为原始评分。旧后端可能为空。
  final num? rawScore;

  /// 该阶段满分：笔试卷面总分，AI/面试固定 100。旧后端可能为空。
  final num? scoreMax;
  final num passScore;
  final bool completed;
  final bool passed;
  final String status;

  /// 节点展示分：优先原始分，缺失时回退百分制。
  num? get displayScore => rawScore ?? score;

  /// 阶段总分：笔试取试卷总分，AI/面试固定 100；未知时返回空。
  num? get effectiveScoreMax =>
      scoreMax ?? (category == 'exam' || category == 'practice' ? null : 100);

  bool get failed => status == 'FAILED';
  bool get pending => score == null;

  String get statusLabel => switch (status) {
    'PASSED' => '已通过',
    'FAILED' => '未通过',
    _ => '待进行',
  };

  String get scoreLabel {
    final max = effectiveScoreMax;
    final maxLabel = max == null ? '—' : jobScoreText(max);
    if (score == null) return '待评分';
    return '${jobScoreText(displayScore!)}/$maxLabel';
  }
}

/// 同一类阶段（AI/笔试/面试/实操）的聚合，score 取最近一次已出分记录。
class JobStageCategory {
  const JobStageCategory({
    required this.category,
    required this.label,
    this.score,
    this.passScore = 0,
    this.completed = 0,
    this.total = 0,
    this.passed = false,
  });

  factory JobStageCategory.fromJson(Map<String, dynamic> json) =>
      JobStageCategory(
        category: '${json['category'] ?? ''}',
        label: jobValue(json['label'], fallback: '阶段'),
        score: jobScore(json['score']),
        passScore: jobScore(json['passScore']) ?? 0,
        completed: int.tryParse('${json['completed'] ?? 0}') ?? 0,
        total: int.tryParse('${json['total'] ?? 0}') ?? 0,
        passed: json['passed'] == true,
      );

  final String category;
  final String label;
  final num? score;
  final num passScore;
  final int completed;
  final int total;
  final bool passed;

  bool get pending => score == null;
  bool get multiRound => total > 1;

  String get countLabel {
    if (!multiRound) return pending ? '待完成' : '';
    if (pending) return '0/$total次待完成';
    if (completed >= total) return '$total次';
    return '$completed/$total次';
  }

  String get statusLabel => pending
      ? '待评分'
      : passed
      ? '已通过'
      : '未通过';
}

/// 岗位阶段通过进度：每阶段独立对照通过分，不再计算综合加权分。
class JobStageProgress {
  const JobStageProgress({
    required this.ai,
    required this.stages,
    required this.rows,
    required this.categories,
    required this.latest,
    required this.active,
    required this.eliminated,
    required this.eliminatedStage,
    required this.passedCount,
    required this.totalStages,
    required this.currentScore,
    required this.currentPassScore,
    required this.currentStatus,
    required this.currentStageName,
  });

  factory JobStageProgress.fromCandidate(Map<String, dynamic> candidate) {
    final raw = candidate['scoreProgress'];
    if (raw is Map) {
      final json = Map<String, dynamic>.from(raw);
      final examPaperMax = jobScore(candidate['examPaperScore']);
      final rows = _rows(json['rows'], fallbackExamMax: examPaperMax);
      final stages = _rows(json['stages'], fallbackExamMax: examPaperMax);
      final aiJson = json['ai'] is Map
          ? Map<String, dynamic>.from(json['ai'] as Map)
          : null;
      return JobStageProgress(
        ai: aiJson == null
            ? null
            : JobStageScoreRow.fromJson(aiJson, fallbackExamMax: examPaperMax),
        stages: stages,
        rows: rows,
        categories: _categories(json['categories']),
        latest: _row(json['latest'], fallbackExamMax: examPaperMax),
        active: _row(json['active'], fallbackExamMax: examPaperMax),
        eliminated: json['eliminated'] == true,
        eliminatedStage: jobValue(json['eliminatedStage'], fallback: ''),
        passedCount: int.tryParse('${json['passedCount'] ?? 0}') ?? 0,
        totalStages: int.tryParse('${json['totalStages'] ?? 0}') ?? rows.length,
        currentScore: jobScore(json['currentScore']),
        currentPassScore: jobScore(json['currentPassScore']),
        currentStatus: '${json['currentStatus'] ?? 'PENDING'}',
        currentStageName: jobValue(json['currentStageName'], fallback: 'AI初筛'),
      );
    }
    // 旧后端仅返回 AI 分时保留最基本的通过信息，避免卡片整块消失
    final aiScore = jobScore(candidate['aiScore']);
    final pass = jobScore(candidate['threshold']) ?? 30;
    final ai = JobStageScoreRow(
      key: 'ai',
      name: 'AI初筛',
      category: 'ai',
      categoryLabel: 'AI评分',
      score: aiScore,
      passScore: pass,
      completed: aiScore != null,
      passed: aiScore != null && aiScore >= pass,
      status: aiScore == null
          ? 'PENDING'
          : aiScore >= pass
          ? 'PASSED'
          : 'FAILED',
    );
    return JobStageProgress(
      ai: ai,
      stages: const [],
      rows: [ai],
      categories: [
        JobStageCategory(
          category: 'ai',
          label: 'AI评分',
          score: aiScore,
          passScore: pass,
          completed: aiScore == null ? 0 : 1,
          total: 1,
          passed: ai.passed,
        ),
      ],
      latest: aiScore == null ? null : ai,
      active: aiScore == null ? ai : null,
      eliminated: aiScore != null && aiScore < pass,
      eliminatedStage: aiScore != null && aiScore < pass ? 'AI初筛' : '',
      passedCount: ai.passed ? 1 : 0,
      totalStages: 1,
      currentScore: aiScore,
      currentPassScore: pass,
      currentStatus: ai.status,
      currentStageName: 'AI初筛',
    );
  }

  final JobStageScoreRow? ai;
  final List<JobStageScoreRow> stages;
  final List<JobStageScoreRow> rows;
  final List<JobStageCategory> categories;
  final JobStageScoreRow? latest;
  final JobStageScoreRow? active;
  final bool eliminated;
  final String eliminatedStage;
  final int passedCount;
  final int totalStages;
  final num? currentScore;
  final num? currentPassScore;
  final String currentStatus;
  final String currentStageName;

  bool get hasData => rows.isNotEmpty;
  bool get hasScore => currentScore != null;

  /// 当前阶段展示分：优先最近一次原始分，缺失时回退百分制。
  num? get currentDisplayScore => latest?.displayScore ?? currentScore;

  /// 当前阶段总分：与最近一次得分来源保持一致。
  num? get currentScoreMax => latest?.effectiveScoreMax;

  String get progressLabel =>
      totalStages == 0 ? '待配置流程' : '$passedCount/$totalStages 阶段通过';

  String get resultLabel => switch (currentStatus) {
    'PASSED' => '已通过',
    'FAILED' => '未通过',
    _ => '待评分',
  };

  String get eliminationLabel {
    if (!eliminated) return '';
    return eliminatedStage.isEmpty ? '已淘汰' : '$eliminatedStage未通过';
  }

  static List<JobStageScoreRow> _rows(Object? raw, {num? fallbackExamMax}) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (row) => JobStageScoreRow.fromJson(
            Map<String, dynamic>.from(row),
            fallbackExamMax: fallbackExamMax,
          ),
        )
        .toList(growable: false);
  }

  static List<JobStageCategory> _categories(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => JobStageCategory.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  static JobStageScoreRow? _row(Object? raw, {num? fallbackExamMax}) =>
      raw is Map
      ? JobStageScoreRow.fromJson(
          Map<String, dynamic>.from(raw),
          fallbackExamMax: fallbackExamMax,
        )
      : null;
}
