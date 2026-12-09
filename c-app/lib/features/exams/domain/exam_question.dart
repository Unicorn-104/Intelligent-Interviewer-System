import 'dart:convert';

int examInt(Object? value, [int fallback = 0]) =>
    int.tryParse('$value') ?? fallback;

class ExamOption {
  const ExamOption(this.key, this.text);
  final String key, text;
}

class ExamQuestion {
  ExamQuestion.fromJson(Map<String, dynamic> json)
    : id = examInt(json['questionId']),
      type = examInt(json['type']),
      content = (json['content'] ?? '').toString(),
      score = (json['score'] ?? '').toString(),
      answer = (json['answer'] ?? '').toString(),
      customTypeName = (json['typeName'] ?? '').toString().trim(),
      options = _options(json['options'], examInt(json['type'])) {
    if (id <= 0 ||
        ![1, 2, 3, 4, 5, 6].contains(type) ||
        content.trim().isEmpty ||
        (type <= 3 && options.length < 2)) {
      throw const FormatException('invalid exam question');
    }
  }

  final int id, type;
  final String content, score, answer, customTypeName;
  final List<ExamOption> options;
  bool get hasChoices => type <= 3 || (type == 6 && options.isNotEmpty);
  // The candidate API does not expose the standard answer or a choice mode
  // for custom questions. Allow one or more selections as the stem requires.
  bool get allowsMultiple => type == 2 || (type == 6 && hasChoices);
  String get typeLabel => type == 6
      ? (customTypeName.isEmpty ? '自定义题' : customTypeName)
      : const {1: '单选题', 2: '多选题', 3: '判断题', 4: '简答题', 5: '编程题'}[type]!;

  static List<ExamOption> _options(Object? raw, int type) {
    if (raw is String) {
      try {
        raw = jsonDecode(raw);
      } catch (_) {
        raw = null;
      }
    }
    final result = <ExamOption>[];
    if (raw is Map) {
      for (final entry in raw.entries) {
        result.add(ExamOption(entry.key.toString(), entry.value.toString()));
      }
    } else if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        final item = raw[i];
        final fallback = String.fromCharCode(65 + i);
        if (item is Map) {
          final key =
              (item['key'] ?? item['value'] ?? item['label'] ?? fallback)
                  .toString();
          result.add(
            ExamOption(
              key,
              (item['text'] ?? item['content'] ?? item['label'] ?? '')
                  .toString(),
            ),
          );
        } else {
          final text = '$item';
          final prefix = RegExp(r'^([A-Z])[.、．:：)）]\s*').firstMatch(text);
          result.add(
            ExamOption(
              prefix?.group(1) ?? fallback,
              prefix == null ? text : text.substring(prefix.end),
            ),
          );
        }
      }
    }
    if (type == 3 && result.isEmpty) {
      return const [ExamOption('A', '正确'), ExamOption('B', '错误')];
    }
    return result;
  }

  Set<String> selected(String answer) {
    if (type == 3) {
      if (['对', '正确', 'true'].contains(answer)) return {'A'};
      if (['错', '错误', 'false'].contains(answer)) return {'B'};
    }
    if (!allowsMultiple) return {answer};
    try {
      final list = jsonDecode(answer);
      if (list is List) return list.map((e) => '$e').toSet();
    } catch (_) {
      /* Legacy answers use concatenated letters. */
    }
    return answer
        .split(RegExp(r'[,，\s]+'))
        .where((e) => e.isNotEmpty)
        .expand(
          (e) => options.every((o) => o.key.length == 1) ? e.split('') : [e],
        )
        .toSet();
  }
}
