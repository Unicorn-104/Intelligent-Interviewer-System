import 'dart:convert';

/// 五维评分键与展示名称统一在此维护；后端落库键固定为 1-5。
const reviewDimensionLabels = <String, String>{
  '1': '专业能力',
  '2': '沟通表达',
  '3': '问题解决',
  '4': '文化契合',
  '5': '发展潜力',
};

int asInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? fallback;
}

double asDouble(Object? value, {double fallback = 0}) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}') ?? fallback;
}

String reviewStatusOf(Map<String, dynamic> review) {
  final hrStatus = asInt(review['hrStatus'], fallback: -1);
  final recommendation = review['hrRecommendation'];
  if (hrStatus == 1 && asInt(recommendation, fallback: -1) == 0) {
    return 'rejected';
  }
  if (hrStatus == 1 || hrStatus == 2) return 'confirmed';
  return 'pending';
}

bool hasGeneratedReport(Map<String, dynamic> review) =>
    asInt(review['reportStatus']) == 2 && review['overallScore'] != null;

bool isReportGenerating(Map<String, dynamic> review) =>
    asInt(review['reportStatus']) == 1;

String roundLabel(Map<String, dynamic> review) {
  final round = asInt(review['round'], fallback: 0);
  final total = asInt(review['totalRounds'], fallback: 0);
  if (round <= 0) return '面试';
  if (total > 0) {
    return round >= total ? '终面 · 第$round轮' : '第$round/$total轮';
  }
  return '第$round轮';
}

bool isFinalRound(Map<String, dynamic> review) {
  final round = asInt(review['round'], fallback: 0);
  final total = asInt(review['totalRounds'], fallback: 0);
  return total > 0 && round >= total;
}

String reportErrorText(Object? code) {
  return switch ('${code ?? ''}') {
    'INSUFFICIENT_DATA' => '面试录音内容不足，无法生成报告',
    'EVIDENCE_MISMATCH' => 'AI 评分依据与逐字稿不匹配，请重新生成',
    'MODEL_UNAVAILABLE' => 'AI 模型暂不可用，请稍后重试',
    'RECORDING_NOT_READY' => '面试录像仍在处理中，请稍后重试',
    'RECORDING_MISSING' => '未找到本场面试录像',
    'RECORDING_INVALID' => '面试录像地址无效，无法转写',
    'RECORDING_FAILED' => '面试录像处理失败',
    'AUDIO_EMPTY' => '录像中没有有效声音，无法转写',
    'AUDIO_TOO_LARGE' => '录像文件过大，暂不支持转写',
    'ASR_UNAVAILABLE' => '语音识别服务暂不可用',
    'ASR_UPSTREAM_FAILED' => '语音识别服务处理失败，请重新生成',
    'ASR_INVALID_RESPONSE' => '语音识别结果异常，请重新生成',
    'ASR_INTERRUPTED' => '语音识别超时，请重新生成',
    _ when '${code ?? ''}'.startsWith('ASR_') => '语音转写失败，请重新生成',
    _ => '报告生成失败，请稍后重试',
  };
}

String reportStatusText(Map<String, dynamic> review) {
  if (hasGeneratedReport(review)) {
    return 'AI 报告已生成';
  }
  return switch (asInt(review['reportStatus'])) {
    1 => 'AI 报告生成中',
    3 => 'AI 报告生成失败',
    _ => 'AI 报告待生成',
  };
}

/// 后端详情里 dimensionScores 可能是 JSON 字符串，也可能是已解析 Map。
Map<String, Map<String, dynamic>> parseDimensionScores(Object? raw) {
  Object? decoded = raw;
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
  }
  if (decoded is! Map) return const {};
  final result = <String, Map<String, dynamic>>{};
  for (final entry in decoded.entries) {
    final key = '${entry.key}';
    final value = entry.value;
    if (value is Map) {
      result[key] = {
        'score': asDouble(value['score']),
        'evidence': (value['evidence'] as List? ?? const [])
            .map((item) => '$item')
            .where((item) => item.trim().isNotEmpty)
            .toList(),
      };
    } else if (value is num) {
      result[key] = {'score': value.toDouble(), 'evidence': const <String>[]};
    }
  }
  return result;
}

String roleLabel(Object? role) {
  return switch (asInt(role)) {
    1 => '面试官',
    2 => 'AI 面试官',
    3 => '候选人',
    _ => '系统',
  };
}
