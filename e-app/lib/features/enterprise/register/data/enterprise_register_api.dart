import 'dart:convert';
import 'dart:typed_data';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/enterprise_api_client.dart';
import '../../profile/data/company_logo.dart';

/// 注册页图形验证码。
class RegisterCaptcha {
  const RegisterCaptcha({required this.enabled, this.uuid, this.bytes});

  final bool enabled;
  final String? uuid;
  final Uint8List? bytes;
}

/// 企业自助注册的匿名接口。
class EnterpriseRegisterApi {
  EnterpriseRegisterApi({ApiClient? client, EnterpriseApiClient? uploadClient})
    : _client = client ?? ApiClient(),
      _uploadClient = uploadClient ?? EnterpriseApiClient(),
      _ownsClient = client == null;

  final ApiClient _client;
  final EnterpriseApiClient _uploadClient;
  final bool _ownsClient;

  Future<RegisterCaptcha> loadCaptcha() async {
    final response = await _client.get('/captchaImage');
    final enabled = response['captchaEnabled'];
    if (enabled is! bool) throw const FormatException('验证码配置无效');
    if (!enabled) return const RegisterCaptcha(enabled: false);
    final uuid = response['uuid']?.toString().trim() ?? '';
    final image = response['img']?.toString() ?? '';
    if (uuid.isEmpty || image.isEmpty) {
      throw const FormatException('验证码响应不完整');
    }
    final bytes = base64Decode(image);
    if (bytes.isEmpty) throw const FormatException('验证码图片为空');
    return RegisterCaptcha(enabled: true, uuid: uuid, bytes: bytes);
  }

  Future<void> sendEmailCode(String email) async {
    await _client.post(
      '/register/enterprise/email/code',
      body: {'email': email},
    );
  }

  Future<void> submit(Map<String, Object?> body, CompanyLogo license) async {
    final fields = <String, String>{};
    for (final entry in body.entries) {
      final value = entry.value;
      if (value == null) continue;
      fields[entry.key] = value.toString();
    }
    fields['clientType'] = 'eapp';
    await _uploadClient.uploadFile(
      '/register/enterprise/apply',
      filename: license.name,
      bytes: license.bytes,
      fieldName: 'file',
      mimeType: license.mimeType,
      fields: fields,
      errorLabel: '营业执照',
      receiveTimeout: const Duration(seconds: 60),
    );
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
