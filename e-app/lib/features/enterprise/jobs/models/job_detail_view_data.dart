import 'dart:convert';

/// Each remote section retains its own data, error and request generation.
class JobSectionState<T> {
  JobSectionState({this.data, this.loading = true, this.error});
  T? data;
  bool loading;
  String? error;
  int request = 0;
}

int? jobPositiveId(Object? raw) {
  final id = int.tryParse('$raw');
  return id != null && id > 0 ? id : null;
}

String jobValue(Object? raw, {String fallback = '未填写'}) {
  final value = raw?.toString().trim() ?? '';
  return value.isEmpty ? fallback : value;
}

num? jobScore(Object? raw) {
  final value = num.tryParse('$raw');
  return value != null && value.isFinite ? value : null;
}

List<Map<String, dynamic>> jobMaps(Object? raw, String field) {
  if (raw is! List || raw.any((row) => row is! Map)) {
    throw FormatException('$field数据格式不正确');
  }
  return List.unmodifiable(
    raw.map(
      (row) => Map<String, dynamic>.unmodifiable(
        Map<String, dynamic>.from(row as Map),
      ),
    ),
  );
}

Map<String, dynamic> jobObject(Object? raw, String field) {
  if (raw is! Map) {
    throw FormatException('$field数据格式不正确');
  }
  return Map<String, dynamic>.from(raw);
}

class JobDetailViewData {
  JobDetailViewData._(this.job, this.candidates, this.funnel, this.stages);

  factory JobDetailViewData.fromJson(Map<String, dynamic> data) {
    final job = jobObject(data['job'], '岗位');
    if (jobPositiveId(job['posId']) == null) {
      throw const FormatException('岗位数据缺少有效ID');
    }
    return JobDetailViewData._(
      Map.unmodifiable(job),
      jobMaps(data['candidates'], '求职者'),
      Map.unmodifiable(
        jobObject(data['funnel'] ?? <String, dynamic>{}, '投递概览'),
      ),
      jobMaps(data['stages'] ?? <Object>[], '阶段'),
    );
  }

  final Map<String, dynamic> job;
  final List<Map<String, dynamic>> candidates;
  final Map<String, dynamic> funnel;
  final List<Map<String, dynamic>> stages;
  bool get tooManyCandidates => candidates.length > 100;

  Map<String, dynamic> get description {
    final raw = job['jdJson'];
    if (raw == null || raw == '') {
      return const {};
    }
    return jobObject(raw is String ? jsonDecode(raw) : raw, '岗位描述');
  }
}

List<String> jobLines(Object? raw) {
  if (raw == null) {
    return const [];
  }
  if (raw is! List || raw.any((item) => item is! String)) {
    throw const FormatException('岗位正文格式不正确');
  }
  return List.unmodifiable(
    raw
        .cast<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty),
  );
}

String jobSalary(Map<String, dynamic> job) {
  final min = jobScore(job['salaryMin']);
  final max = jobScore(job['salaryMax']);
  if (min == null && max == null) {
    return '薪资面议';
  }
  return '¥${min ?? '未填写'} – ${max ?? '未填写'} / 月';
}

List<Map<String, dynamic>> jobProfileSkills(Map<String, dynamic> data) {
  final profile = data['jdProfile'];
  if (profile != null && profile is! Map) {
    throw const FormatException('JD画像格式不正确');
  }
  final raw = data['skills'];
  if (raw is List && raw.isNotEmpty) {
    final skills = jobMaps(raw, '技能');
    if (skills.any(
      (skill) =>
          skill['name'] is! String || (skill['name'] as String).trim().isEmpty,
    )) {
      throw const FormatException('技能名称格式不正确');
    }
    return skills;
  }
  if (raw != null && raw is! List) {
    throw const FormatException('技能格式不正确');
  }
  final legacy = profile is Map ? profile['skills'] : null;
  if (legacy is List && legacy.every((item) => item is String)) {
    return List.unmodifiable(
      legacy
          .cast<String>()
          .where((name) => name.trim().isNotEmpty)
          .map((name) => {'name': name, 'required': null}),
    );
  }
  return const [];
}

String jobSkillLabel(Object? value) => switch (int.tryParse('$value')) {
  1 => '必备',
  0 => '加分',
  _ => '未注明',
};

class JobRankedCandidate {
  const JobRankedCandidate(
    this.candidate,
    this.score,
    this.resultScore,
    this.originalIndex, {
    this.examScoreRate,
  });
  final Map<String, dynamic> candidate;
  final num? score;
  final num? resultScore;
  final int originalIndex;

  /// 笔试阶段使用系统笔试得分换算的百分制分数；非笔试阶段为 null。
  final num? examScoreRate;
}

/// The detail response is the only source of membership and original order.
List<JobRankedCandidate> rankJobCandidates(
  List<Map<String, dynamic>> candidates,
  List<Map<String, dynamic>> results,
) {
  final byId = <int, Map<String, dynamic>>{};
  for (final result in results) {
    final id = jobPositiveId(result['resultId']);
    if (id != null) {
      byId.putIfAbsent(id, () => result);
    }
  }
  final ranked = <JobRankedCandidate>[];
  for (var index = 0; index < candidates.length; index++) {
    final candidate = candidates[index];
    final result = byId[jobPositiveId(candidate['talId'])];
    final resultScore = jobScore(result?['totalScore']);
    // 笔试字段只在独立评分结果中返回，岗位详情候选人不包含这些字段，
    // 合并后卡片才能展示笔试分数与评分报告入口。
    final mergedCandidate = Map<String, dynamic>.from(candidate);
    if (result != null) {
      for (final key in const [
        'avatar',
        'examRecordId',
        'examScore',
        'examPaperScore',
        'examPassStatus',
        'examAiStatus',
        'examScoreRate',
        'aiScore',
        'scoreProgress',
        'currentScore',
        'currentPassScore',
        'currentStageStatus',
        'suggestedStageName',
        'eliminated',
        'eliminatedStage',
        'scoreSummary',
        'scoreBreakdown',
        'endReason',
        'endRemark',
      ]) {
        if (result[key] != null) mergedCandidate[key] = result[key];
      }
      if (mergedCandidate['aiScore'] == null && resultScore != null) {
        mergedCandidate['aiScore'] = resultScore;
      }
    }
    // 当前阶段得分优先；淘汰候选人继续保留分数，仅排在未淘汰者之后。
    final progress = mergedCandidate['scoreProgress'];
    final currentScore =
        jobScore(mergedCandidate['currentScore']) ??
        (progress is Map ? jobScore(progress['currentScore']) : null);
    final isExamStage = '${candidate['currentStageType'] ?? ''}' == '1';
    final examScoreRate = isExamStage
        ? jobScore(mergedCandidate['examScoreRate'])
        : null;
    final score =
        currentScore ??
        examScoreRate ??
        (result != null ? resultScore : jobScore(candidate['matchScore']));
    ranked.add(
      JobRankedCandidate(
        mergedCandidate,
        score,
        resultScore,
        index,
        examScoreRate: examScoreRate,
      ),
    );
  }
  ranked.sort((a, b) {
    final leftEliminated = _candidateEliminated(a.candidate);
    final rightEliminated = _candidateEliminated(b.candidate);
    if (leftEliminated != rightEliminated) {
      return leftEliminated ? 1 : -1;
    }
    final left = a.score;
    final right = b.score;
    if (left == null && right != null) {
      return 1;
    }
    if (left != null && right == null) {
      return -1;
    }
    final comparison = left == null ? 0 : right!.compareTo(left);
    return comparison == 0
        ? a.originalIndex.compareTo(b.originalIndex)
        : comparison;
  });
  return List.unmodifiable(ranked);
}

bool _candidateEliminated(Map<String, dynamic> candidate) {
  if (candidate['eliminated'] == true) return true;
  final progress = candidate['scoreProgress'];
  return progress is Map && progress['eliminated'] == true;
}

/// Reconstructs the existing save API's flat stage fields, preserving config.
Map<String, Object?> jobWorkflowSaveBody(Map<String, dynamic> data) {
  final template = data['template'] == null
      ? <String, dynamic>{}
      : jobObject(data['template'], '流程模板');
  final rawStages = jobMaps(data['stages'], '招聘流程');
  final byType = <int, Map<String, dynamic>>{};
  for (final stage in rawStages) {
    final type = int.tryParse('${stage['type']}');
    if (type != 1 && type != 3) continue;
    byType.putIfAbsent(type!, () => stage);
  }
  final stages = <Map<String, dynamic>>[];
  for (final type in [1, 3]) {
    final stage = byType[type];
    if (stage == null) continue;
    final normalized = Map<String, dynamic>.from(stage);
    final name = '${normalized['name'] ?? ''}'.trim();
    normalized['name'] = name.isEmpty
        ? (type == 1
              ? '\u5728\u7ebf\u7b14\u8bd5'
              : 'HR\u7efc\u5408\u9762\u8bd5')
        : name;
    normalized['type'] = type;
    stages.add(normalized);
  }
  return {
    'templateName': template['name']?.toString() ?? '岗位招聘流程',
    'stages': stages.map((stage) {
      final raw = stage['configJson'];
      final config = raw == null || raw == ''
          ? <String, dynamic>{}
          : jobObject(raw is String ? jsonDecode(raw) : raw, '阶段配置');
      return <String, Object?>{
        ...config,
        'stageId': stage['stageId'] ?? stage['id'],
        'name': stage['name']?.toString() ?? '',
        'type': int.tryParse('${stage['type']}') ?? 3,
        // 所有阶段按顺序必做：不允许跳过，未通过即淘汰。
        'required': true,
        'skip': false,
        'terminate': true,
        'threshold': (int.tryParse('${stage['threshold']}') ?? 70).clamp(
          1,
          100,
        ),
      };
    }).toList(),
  };
}
