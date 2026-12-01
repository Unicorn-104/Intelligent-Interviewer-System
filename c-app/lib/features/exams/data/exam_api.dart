import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

class ExamApi {
  const ExamApi(this.client, this.token);
  final ApiClient client;
  final String token;

  Map<String, dynamic> _data(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is! Map) throw const ApiException('笔试信息暂不可用，请重试');
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> entry(int scheduleId) async => _data(
    await client.get('/candidate/exam/schedule/$scheduleId', token: token),
  );

  Future<Map<String, dynamic>> start(int scheduleId) async => _data(
    await client.post(
      '/candidate/exam/schedule/$scheduleId/start',
      token: token,
    ),
  );

  Future<Map<String, dynamic>> save(
    int recordId,
    List<Map<String, dynamic>> answers,
  ) async => _data(
    await client.post(
      '/candidate/exam/record/$recordId/save',
      token: token,
      body: {'answers': answers},
    ),
  );

  Future<Map<String, dynamic>> submit(
    int recordId,
    List<Map<String, dynamic>> answers,
  ) async => _data(
    await client.post(
      '/candidate/exam/record/$recordId/submit',
      token: token,
      body: {'answers': answers},
    ),
  );
}
