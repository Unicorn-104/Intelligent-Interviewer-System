import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../config/app_config.dart';
import 'api_exception.dart';
import 'session_expiry_controller.dart';

/// P7 联调统一 HTTP 客户端（dio 封装，新增文件，不动现有 ApiClient）。
///
/// 职责：
/// 1. baseUrl：复用 AppConfig.apiBaseUrl（默认通过模拟器宿主地址连接本机后端，
///    其他环境可通过 --dart-define=API_BASE_URL 覆盖）；
/// 2. 超时：复用 AppConfig.requestTimeout（15s）；
/// 3. Token 注入：优先读取 FlutterSecureStorage（键名与 auth_controller 一致
///    `enterprise_access_token`）；无登录态时回退到 `--dart-define=DEV_TOKEN`
///    传入的联调令牌（TODO(P7): 正式接入登录流程后移除回退逻辑）；
/// 4. 统一错误处理：RuoYi AjaxResult 解包（code!=200 抛 ApiException）、
///    401 友好提示、网络异常兜底文案，页面可直接 catch ApiException 展示。
class EnterpriseApiClient {
  EnterpriseApiClient({Dio? dio}) : _dio = dio ?? _buildDio();

  static const _storage = FlutterSecureStorage();

  /// 与 auth_controller 的 Token 存储键保持一致（复用现有登录 Token）
  static const _tokenKey = 'enterprise_access_token';

  // ============================================================
  // TODO: 仅限联调，生产环境必须移除，改为真实登录流程
  // 联调兜底令牌（后端令牌有效期 30 分钟），通过
  // --dart-define=DEV_TOKEN=<token> 传入；禁止用于生产环境。
  // ============================================================
  static const _devToken = String.fromEnvironment(
    'DEV_TOKEN',
    defaultValue: '',
  );

  final Dio _dio;

  static Dio _buildDio() {
    return Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: AppConfig.requestTimeout,
        receiveTimeout: AppConfig.requestTimeout,
        headers: const {
          HttpHeaders.contentTypeHeader: 'application/json',
          HttpHeaders.acceptHeader: 'application/json',
        },
      ),
    );
  }

  void _expireSessionIfNeeded(ApiException failure, String? token) {
    if (failure.isUnauthorized && token != null && token.isNotEmpty) {
      SessionExpiryController.instance.expire();
    }
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, Object?>? query,
    Duration? timeout,
  }) => _request('GET', path, query: query, timeout: timeout);

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, Object?>? body,
    Duration? timeout,
  }) => _request('POST', path, body: body, timeout: timeout);

  Future<Map<String, dynamic>> put(String path, {Map<String, Object?>? body}) =>
      _request('PUT', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _request('DELETE', path);

  /// Uploads one document without changing the JSON request defaults.
  /// Returns the AjaxResult envelope; callers validate and map its data.
  Future<Map<String, dynamic>> uploadFile(
    String path, {
    required String filename,
    required Uint8List bytes,
    String fieldName = 'file',
    String? mimeType,
    Map<String, String>? fields,
    String errorLabel = '文档',
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    Duration receiveTimeout = const Duration(seconds: 180),
  }) async {
    final token = await _readToken();
    final isDocument = errorLabel == '文档';
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: FormData.fromMap({
          ...?fields,
          fieldName: MultipartFile.fromBytes(
            bytes,
            filename: filename,
            contentType: mimeType == null ? null : DioMediaType.parse(mimeType),
          ),
        }),
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(
          contentType: Headers.multipartFormDataContentType,
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: receiveTimeout,
          followRedirects: false,
          headers: (token == null || token.isEmpty)
              ? null
              : {HttpHeaders.authorizationHeader: 'Bearer $token'},
        ),
      );
      final decoded = response.data;
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException('后端响应格式不正确');
      }
      final status = response.statusCode;
      final code = int.tryParse('${decoded['code']}');
      if (status == null || status < 200 || status >= 300 || code != 200) {
        final failure = _uploadFailure(status, decoded, errorLabel);
        _expireSessionIfNeeded(failure, token);
        throw failure;
      }
      return decoded;
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) rethrow;
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
          throw ApiException(
            isDocument ? '文档上传超时，请检查网络后重试' : '$errorLabel上传超时，请检查网络后重试',
          );
        case DioExceptionType.receiveTimeout:
          throw ApiException(
            isDocument ? '文档解析等待超时，请稍后重试' : '$errorLabel处理等待超时，请稍后重试',
          );
        case DioExceptionType.badResponse:
          final failure = _uploadFailure(
            error.response?.statusCode,
            error.response?.data,
            errorLabel,
          );
          _expireSessionIfNeeded(failure, token);
          throw failure;
        default:
          throw ApiException(
            isDocument ? '暂时无法连接解析服务，请检查网络后重试' : '暂时无法连接服务，请检查网络后重试',
          );
      }
    }
  }

  ApiException _uploadFailure(int? status, Object? body, String errorLabel) {
    final code = body is Map ? int.tryParse('${body['code']}') : null;
    final isDocument = errorLabel == '文档';
    final failure = switch (status) {
      401 || 403 || 413 || 429 => status,
      _ => code ?? status,
    };
    final fallback = switch (failure) {
      401 => '登录已过期，请重新登录',
      403 => isDocument ? '当前账号没有 JD 文档解析权限' : '当前账号没有上传权限',
      413 => isDocument ? 'JD 文档过大，请选择不超过10MB的文件' : '$errorLabel过大，请选择更小的文件',
      429 => isDocument ? '解析请求过于频繁，请稍后重试' : '请求过于频繁，请稍后重试',
      _ => isDocument ? '文档解析失败，请稍后重试' : '$errorLabel上传失败，请稍后重试',
    };
    final rawMessage = body is Map ? body['msg'] : null;
    final message = rawMessage is String && rawMessage.trim().isNotEmpty
        ? rawMessage
        : fallback;
    return ApiException(message, code: code, statusCode: status);
  }

  /// 下载鉴权二进制资源（如候选人原始简历 PDF）。
  ///
  /// 与 JSON 请求一样注入 Bearer Token；校验 PDF 文件头与 10MB 上限，
  /// 后端错误信封（RuoYi AjaxResult）按 msg 解析为友好提示。
  Future<Uint8List> getBytes(
    String path, {
    Duration receiveTimeout = const Duration(seconds: 60),
    int maxBytes = 10 * 1024 * 1024,
  }) async {
    final token = await _readToken();
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: false,
          receiveTimeout: receiveTimeout,
          headers: {
            HttpHeaders.acceptHeader: 'application/pdf',
            if (token != null && token.isNotEmpty)
              HttpHeaders.authorizationHeader: 'Bearer $token',
          },
        ),
      );
      final status = response.statusCode ?? 0;
      final data = response.data;
      if (status < 200 || status >= 300 || data == null) {
        final failure = ApiException(
          _bytesErrorMessage(data) ?? '原始简历下载失败，请稍后重试',
          statusCode: status,
        );
        _expireSessionIfNeeded(failure, token);
        throw failure;
      }
      if (data.length > maxBytes) {
        throw const ApiException('原始简历超过 10MB，暂不支持预览');
      }
      final bytes = Uint8List.fromList(data);
      if (!_looksLikePdf(bytes)) {
        throw ApiException(
          _bytesErrorMessage(data) ?? '响应不是有效的 PDF 文件',
          statusCode: status,
        );
      }
      return bytes;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        final failure = ApiException(
          '登录已过期或令牌无效，请重新登录（401）',
          code: 401,
          statusCode: 401,
        );
        _expireSessionIfNeeded(failure, token);
        throw failure;
      }
      throw ApiException(
        '网络异常：${e.message ?? '请检查后端服务与网络连接'}',
        statusCode: e.response?.statusCode,
      );
    }
  }

  String? _bytesErrorMessage(List<int>? data) {
    if (data == null || data.isEmpty) return null;
    try {
      final decoded = jsonDecode(utf8.decode(data, allowMalformed: true));
      if (decoded is Map) {
        final msg = decoded['msg'];
        if (msg is String && msg.trim().isNotEmpty) return msg;
        if (int.tryParse('${decoded['code']}') == 401) {
          return '登录已过期或令牌无效，请重新登录（401）';
        }
      }
    } catch (_) {
      // 非 JSON 错误体走默认文案
    }
    return null;
  }

  bool _looksLikePdf(Uint8List bytes) =>
      bytes.length >= 5 &&
      bytes[0] == 0x25 && // %
      bytes[1] == 0x50 && // P
      bytes[2] == 0x44 && // D
      bytes[3] == 0x46 && // F
      bytes[4] == 0x2D; // -

  /// 读取登录令牌：SecureStorage 优先，联调兜底令牌次之
  Future<String?> _readToken() async {
    try {
      final stored = await _storage.read(key: _tokenKey);
      if (stored != null && stored.isNotEmpty) return stored;
    } catch (_) {
      // 存储读取失败时走兜底令牌
    }
    return _devToken.isEmpty ? null : _devToken;
  }

  /// Authenticated SSE only. Does not change JSON requests or retry a submitted action.
  Stream<List<int>> eventBytes(
    String path, {
    required CancelToken cancelToken,
  }) async* {
    final token = await _readToken();
    try {
      final response = await _dio.get<ResponseBody>(
        path,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
          receiveTimeout: const Duration(seconds: 30),
          validateStatus: (status) =>
              status != null && status >= 200 && status < 500,
          headers: {
            HttpHeaders.acceptHeader: 'text/event-stream',
            HttpHeaders.cacheControlHeader: 'no-cache',
            if (token != null && token.isNotEmpty)
              HttpHeaders.authorizationHeader: 'Bearer $token',
          },
        ),
      );
      final body = response.data;
      if (body == null) throw const ApiException('流式响应为空');
      // Drain Dio's eventual cancellation event even after the caller unsubscribes.
      final bytesStream = body.stream.asBroadcastStream();
      final contentType = response.headers
          .value(Headers.contentTypeHeader)
          ?.split(';')
          .first
          .trim()
          .toLowerCase();
      if (response.statusCode != 200 || contentType != 'text/event-stream') {
        int? code;
        if (contentType == 'application/json') {
          final bytes = BytesBuilder(copy: false);
          await for (final chunk in bytesStream.timeout(
            const Duration(seconds: 10),
          )) {
            if (bytes.length + chunk.length > 32768) {
              throw const ApiException('流式接口响应异常');
            }
            bytes.add(chunk);
          }
          final decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
          if (decoded is Map) code = int.tryParse('${decoded['code']}');
        }
        final status = response.statusCode;
        final failure = ApiException(
          code == 401 || status == 401 ? '登录已失效，请重新登录' : '流式服务暂不可用，请刷新回答状态',
          code: code,
          statusCode: status,
        );
        _expireSessionIfNeeded(failure, token);
        throw failure;
      }
      yield* bytesStream.timeout(const Duration(seconds: 30));
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) return;
      final failure = ApiException(
        error.response?.statusCode == 401
            ? '登录已失效，请重新登录'
            : '流式连接中断，请刷新恢复，不会重复发送问题',
        statusCode: error.response?.statusCode,
      );
      _expireSessionIfNeeded(failure, token);
      throw failure;
    } finally {
      if (!cancelToken.isCancelled) cancelToken.cancel('流式连接已关闭');
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, Object?>? query,
    Map<String, Object?>? body,
    Duration? timeout,
  }) async {
    final token = await _readToken();
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          method: method,
          connectTimeout: timeout,
          sendTimeout: timeout,
          receiveTimeout: timeout,
          headers: (token == null || token.isEmpty)
              ? null
              : {HttpHeaders.authorizationHeader: 'Bearer $token'},
        ),
      );
      final decoded = response.data;
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException('后端响应格式不正确');
      }
      final code = int.tryParse('${decoded['code'] ?? response.statusCode}');
      if ((response.statusCode ?? 0) < 200 ||
          (response.statusCode ?? 0) >= 300 ||
          (code != null && code != 200)) {
        final failure = ApiException(
          decoded['msg']?.toString() ?? '请求失败，请稍后重试',
          code: code,
          statusCode: response.statusCode,
        );
        _expireSessionIfNeeded(failure, token);
        throw failure;
      }
      return decoded;
    } on DioException catch (e) {
      // 401：Token 无效/过期，触发全局登录态失效处理。
      if (e.response?.statusCode == 401) {
        final failure = ApiException(
          '登录已过期或令牌无效，请重新登录（401）',
          code: 401,
          statusCode: 401,
        );
        _expireSessionIfNeeded(failure, token);
        throw failure;
      }
      throw ApiException(
        '网络异常：${e.message ?? '请检查后端服务与网络连接'}',
        statusCode: e.response?.statusCode,
      );
    } on ApiException {
      rethrow;
    }
  }
}
