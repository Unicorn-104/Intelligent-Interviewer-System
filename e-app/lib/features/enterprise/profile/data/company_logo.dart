import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/enterprise_api_client.dart';
import 'avatar_camera.dart';

/// 企业 Logo 图片：与个人头像一致，限制为 5MB 内的 JPG/PNG/GIF/BMP。
class CompanyLogo {
  CompanyLogo({required String name, required Uint8List bytes})
    : name = name.split(RegExp(r'[/\\]')).last,
      bytes = Uint8List.fromList(bytes).asUnmodifiableView() {
    validateSize(bytes.length);
    if (!mimeTypes.containsKey(extension)) {
      throw const FormatException('请选择 JPG、PNG、GIF 或 BMP 图片');
    }
    final data = this.bytes;
    final matches = switch (extension) {
      'jpg' || 'jpeg' =>
        data.length >= 3 && data[0] == 255 && data[1] == 216 && data[2] == 255,
      'png' =>
        data.length >= 8 && base64Encode(data.sublist(0, 8)) == 'iVBORw0KGgo=',
      'gif' =>
        data.length >= 6 && String.fromCharCodes(data.sublist(0, 3)) == 'GIF',
      'bmp' => data.length >= 2 && data[0] == 66 && data[1] == 77,
      _ => false,
    };
    if (!matches) throw const FormatException('图片内容与格式不符，请重新选择');
  }

  static const maxBytes = 5 * 1024 * 1024;
  static const mimeTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'bmp': 'image/bmp',
  };

  final String name;
  final Uint8List bytes;

  String get extension => name.split('.').last.toLowerCase();
  String get mimeType => mimeTypes[extension]!;

  static void validateSize(int size) {
    if (size <= 0) throw const FormatException('图片为空，请重新选择');
    if (size >= maxBytes) throw const FormatException('公司 Logo 图片须小于5MB');
  }
}

/// 选择企业 Logo；返回 null 表示用户取消。
Future<CompanyLogo?> pickCompanyLogo() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: CompanyLogo.mimeTypes.keys.toList(),
  );
  if (file == null) return null;
  if (!CompanyLogo.mimeTypes.containsKey(
    file.name.split('.').last.toLowerCase(),
  )) {
    throw const FormatException('请选择 JPG、PNG、GIF 或 BMP 图片');
  }
  final reported = file.lengthSync() ?? await file.length();
  if (reported != null) CompanyLogo.validateSize(reported);
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in file.readAsByteStream()) {
    CompanyLogo.validateSize(buffer.length + chunk.length);
    buffer.add(chunk);
  }
  final bytes = buffer.takeBytes();
  if (reported != null && reported != bytes.length) {
    throw const FormatException('图片读取不完整，请重新选择');
  }
  return CompanyLogo(name: file.name, bytes: bytes);
}

/// 调用系统相机拍摄企业 Logo；取消返回 null。
Future<CompanyLogo?> captureCompanyLogo() async {
  final captured = await captureAvatarImage();
  if (captured == null) return null;
  return CompanyLogo(name: captured.name, bytes: captured.bytes);
}

/// 上传企业 Logo，优先保存后端返回的站内资源路径。
Future<String> uploadCompanyLogo(
  CompanyLogo logo, {
  EnterpriseApiClient? client,
}) async {
  final response = await (client ?? EnterpriseApiClient()).uploadFile(
    '/common/upload',
    filename: logo.name,
    bytes: logo.bytes,
    fieldName: 'file',
    mimeType: logo.mimeType,
  );
  final path = response['fileName']?.toString().trim() ?? '';
  final url = response['url']?.toString().trim() ?? '';
  final stored = path.isNotEmpty ? path : url;
  if (stored.isEmpty) {
    throw const ApiException('上传服务未返回图片地址，请稍后重试');
  }
  if (stored.length > 255) {
    throw const ApiException('图片地址过长，请压缩或更换图片');
  }
  return stored;
}
