import '../core/network/enterprise_api_client.dart';

/// 企业级通过分默认比例，用于岗位通过分设置中的「恢复默认」。
class PassScoreDefaults {
  const PassScoreDefaults({this.ai = 30, this.exam = 70, this.interview = 70});

  final int ai;
  final int exam;
  final int interview;

  factory PassScoreDefaults.fromJson(Map<String, dynamic> json) {
    return PassScoreDefaults(
      ai: _percent(json['ai'], 30),
      exam: _percent(json['exam'], 70),
      interview: _percent(json['interview'], 70),
    );
  }

  Map<String, Object> toJson() => {
    'ai': ai,
    'exam': exam,
    'interview': interview,
  };

  PassScoreDefaults copyWith({int? ai, int? exam, int? interview}) {
    return PassScoreDefaults(
      ai: ai ?? this.ai,
      exam: exam ?? this.exam,
      interview: interview ?? this.interview,
    );
  }

  static int _percent(Object? raw, int fallback) {
    final value = raw is num ? raw.round() : int.tryParse('${raw ?? ''}');
    if (value == null) return fallback;
    return value.clamp(1, 100);
  }
}

Future<PassScoreDefaults> getPassScoreDefaults() async {
  final response = await EnterpriseApiClient().get(
    '/system/enterprise/settings/pass-defaults',
  );
  final data = response['data'];
  return data is Map
      ? PassScoreDefaults.fromJson(Map<String, dynamic>.from(data))
      : const PassScoreDefaults();
}

Future<PassScoreDefaults> updatePassScoreDefaults(
  PassScoreDefaults defaults,
) async {
  final response = await EnterpriseApiClient().put(
    '/system/enterprise/settings/pass-defaults',
    body: defaults.toJson(),
  );
  final data = response['data'];
  return data is Map
      ? PassScoreDefaults.fromJson(Map<String, dynamic>.from(data))
      : defaults;
}
