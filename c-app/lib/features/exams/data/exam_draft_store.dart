import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ExamDraftStore {
  ExamDraftStore({required String backend, required int userId})
    : _namespace = base64Url.encode(utf8.encode('$backend/$userId'));

  final String _namespace;
  final _storage = const FlutterSecureStorage();
  String _key(int recordId) => 'exam_draft_${_namespace}_$recordId';

  Future<Map<int, String>> read(int recordId) async {
    final raw = await _storage.read(key: _key(recordId));
    if (raw == null) return {};
    final value = jsonDecode(raw);
    if (value is! Map) return {};
    final result = <int, String>{};
    for (final e in value.entries) {
      final id = int.tryParse(e.key.toString());
      if (id != null && e.value is String) result[id] = e.value as String;
    }
    return result;
  }

  Future<void> write(int recordId, Map<int, String> answers) => _storage.write(
    key: _key(recordId),
    value: jsonEncode(answers.map((key, value) => MapEntry('$key', value))),
  );

  Future<void> clear(int recordId) => _storage.delete(key: _key(recordId));
}
