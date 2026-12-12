import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/session_expiry_controller.dart';
import '../../theme/app_theme.dart';
import 'login/enterprise_login_visuals.dart';
import 'login/legal_documents.dart';
import 'register/enterprise_register_page.dart';

/// 使用企业端原有的令牌存储键；已有业务 API 会从同一位置读取令牌。
class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.authenticatedBuilder,
    this.client,
    this.storage,
    this.captchaTimeout = const Duration(seconds: 10),
  });

  final ApiClient? client;
  final FlutterSecureStorage? storage;

  /// 单独限制验证码请求，避免手机网络不可达时一直停在“正在加载”。
  final Duration captchaTimeout;

  final Widget Function(BuildContext context, VoidCallback onLogout)
  authenticatedBuilder;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  FlutterSecureStorage get _storage =>
      widget.storage ?? const FlutterSecureStorage();
  static const _tokenKey = 'enterprise_access_token';

  late final ApiClient _client;
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _captcha = TextEditingController();
  final _email = TextEditingController();
  final _emailCode = TextEditingController();

  bool _checking = true;
  bool _busy = false;
  bool _authenticated = false;
  bool _handlingSessionExpiry = false;
  bool _sessionExpired = false;
  bool _obscurePassword = true;
  String? _error;
  bool _emailMode = false;
  bool _agreed = false;
  bool _agreementRequired = false;
  bool _captchaLoading = false;
  bool _captchaEnabled = false;
  int _captchaRequest = 0;
  String? _captchaUuid;
  Uint8List? _captchaBytes;
  String? _captchaError;
  bool _emailCodeSending = false;
  int _emailResendSeconds = 0;
  String? _emailCodeSentTo;
  Timer? _emailResendTimer;
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  @override
  void initState() {
    super.initState();
    _client = widget.client ?? ApiClient();
    SessionExpiryController.instance.addListener(_onSessionExpired);
    _restoreSession();
  }

  @override
  void dispose() {
    SessionExpiryController.instance.removeListener(_onSessionExpired);
    _username.dispose();
    _password.dispose();
    _captcha.dispose();
    _email.dispose();
    _emailCode.dispose();
    _emailResendTimer?.cancel();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  Future<void> _restoreSession() async {
    setState(() {
      _checking = true;
      _error = null;
      _sessionExpired = false;
    });
    try {
      final token = await _storage.read(key: _tokenKey);
      if (token == null || token.isEmpty) {
        if (mounted) setState(() => _authenticated = false);
      } else {
        try {
          // 已有令牌优先使用；过期时清理，避免所有业务页持续显示 401。
          await _client.get('/getInfo', token: token);
          if (mounted) setState(() => _authenticated = true);
        } on ApiException catch (error) {
          if (error.isUnauthorized) {
            await _storage.delete(key: _tokenKey);
            if (mounted) setState(() => _authenticated = false);
          } else {
            rethrow;
          }
        }
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '无法读取登录状态，请重试');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
    if (mounted && !_authenticated && _error == null) {
      await _loadCaptcha();
    }
  }

  /// 业务请求返回 401 时，立即清理本地会话并切回登录页，不留在原页面继续操作。
  void _onSessionExpired() {
    if (!mounted || !_authenticated || _busy || _handlingSessionExpiry) return;
    _handlingSessionExpiry = true;
    unawaited(_handleSessionExpiry());
  }

  Future<void> _handleSessionExpiry() async {
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {
      // 即使本地存储清理失败，也必须切回登录页，避免继续使用失效令牌。
    }
    if (!mounted) {
      _handlingSessionExpiry = false;
      return;
    }
    setState(() {
      _authenticated = false;
      _busy = false;
      _error = '登录已失效，请重新登录';
      _sessionExpired = true;
      _password.clear();
    });
    _handlingSessionExpiry = false;
    await _loadCaptcha();
  }

  Future<void> _loadCaptcha() async {
    if (_busy) return;
    final request = ++_captchaRequest;
    setState(() {
      _captchaLoading = true;
      _captchaError = null;
      _captchaUuid = null;
      _captchaBytes = null;
      _captcha.clear();
    });
    try {
      final response = await _client
          .get('/captchaImage')
          .timeout(widget.captchaTimeout);
      if (!mounted || request != _captchaRequest) return;
      final enabled = response['captchaEnabled'];
      if (enabled is! bool) throw const FormatException('验证码配置无效');
      Uint8List? bytes;
      String? uuid;
      if (enabled) {
        uuid = response['uuid']?.toString().trim();
        final image = response['img'];
        if (uuid == null || uuid.isEmpty || image is! String || image.isEmpty) {
          throw const FormatException('验证码响应不完整');
        }
        bytes = base64Decode(image);
        if (bytes.isEmpty) throw const FormatException('验证码图片为空');
        final decoded = await decodeImageFromList(bytes);
        decoded.dispose();
      }
      if (!mounted || request != _captchaRequest) return;
      setState(() {
        _captchaEnabled = enabled;
        _captchaUuid = uuid;
        _captchaBytes = bytes;
      });
    } on TimeoutException {
      if (!mounted || request != _captchaRequest) return;
      // 让超时后迟到的响应失效，避免覆盖已经展示的错误态。
      _captchaRequest++;
      setState(() {
        _captchaLoading = false;
        _captchaError = _captchaConnectionMessage;
      });
    } on ApiException catch (error) {
      if (mounted && request == _captchaRequest) {
        setState(() => _captchaError = _captchaFailureMessage(error));
      }
    } catch (_) {
      if (mounted && request == _captchaRequest) {
        setState(() => _captchaError = '图形验证码加载失败，请重试');
      }
    } finally {
      if (mounted && request == _captchaRequest) {
        setState(() => _captchaLoading = false);
      }
    }
  }

  String get _captchaConnectionMessage => _captchaNetworkMessage('连接登录服务超时');

  String _captchaNetworkMessage(String reason) {
    final authority = Uri.tryParse(AppConfig.apiBaseUrl)?.authority;
    if (authority == null || authority.isEmpty) {
      return '$reason，请检查手机网络后重试';
    }
    return '$reason，请确认手机与 $authority 在同一 Wi-Fi 后重试';
  }

  String _captchaFailureMessage(ApiException error) {
    final message = error.message.trim();
    if (message.contains('网络异常') ||
        message.contains('无法连接') ||
        message.contains('连接后端超时')) {
      return _captchaNetworkMessage('无法连接登录服务');
    }
    return error.message;
  }

  String get _normalizedEmail => _email.text.trim().toLowerCase();
  bool get _emailLooksValid => _emailPattern.hasMatch(_normalizedEmail);
  int get _emailResendRemaining =>
      _emailCodeSentTo == _normalizedEmail ? _emailResendSeconds : 0;

  void _onEmailChanged(String value) {
    final normalized = value.trim().toLowerCase();
    if (_emailCodeSentTo != null && _emailCodeSentTo != normalized) {
      _emailResendTimer?.cancel();
      _emailCode.clear();
      _emailCodeSentTo = null;
      _emailResendSeconds = 0;
    }
    if (_error != null) setState(() => _error = null);
    setState(() {});
  }

  void _startEmailResendTimer() {
    _emailResendTimer?.cancel();
    _emailResendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_emailResendSeconds <= 1) {
        timer.cancel();
        setState(() => _emailResendSeconds = 0);
      } else {
        setState(() => _emailResendSeconds--);
      }
    });
  }

  Future<void> _sendEmailCode() async {
    if (_busy || _emailCodeSending) return;
    if (!_emailLooksValid) {
      setState(() => _error = '请输入有效邮箱地址');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _emailCodeSending = true;
      _error = null;
    });
    try {
      await _client.post(
        '/enterprise/auth/email/code',
        body: {'email': _normalizedEmail},
      );
      if (!mounted) return;
      setState(() {
        _emailCodeSentTo = _normalizedEmail;
        _emailResendSeconds = 60;
      });
      _startEmailResendTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(milliseconds: 1800),
          content: Text('验证码已发送，请查收邮箱'),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '验证码发送失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _emailCodeSending = false);
    }
  }

  bool _ensureAgreement() {
    if (_agreed) return true;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _agreementRequired = true);
    return false;
  }

  Future<void> _loginWithEmailCode() async {
    if (_busy) return;
    final email = _normalizedEmail;
    final code = _emailCode.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _error = '请输入有效邮箱地址');
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = '请输入 6 位邮箱验证码');
      return;
    }
    if (!_ensureAgreement()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var authenticated = false;
    try {
      final response = await _client.post(
        '/enterprise/auth/email/login',
        body: {'email': email, 'emailCode': code},
      );
      final token = response['token']?.toString();
      if (token == null || token.isEmpty) {
        throw const ApiException('登录响应未包含令牌');
      }
      await _client.get('/getInfo', token: token);
      await _storage.write(key: _tokenKey, value: token);
      authenticated = true;
      if (mounted) setState(() => _authenticated = true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '保存登录状态失败，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!authenticated && mounted) {
      setState(() => _emailCode.clear());
    }
  }

  Future<void> _login() async {
    if (_busy) return;
    if (_emailMode) {
      await _loginWithEmailCode();
      return;
    }
    if (_captchaLoading || _captchaError != null) return;
    if (!_formKey.currentState!.validate()) return;
    if (!_ensureAgreement()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var authenticated = false;
    try {
      // 图形验证码开启时使用后端已有的验证码校验分支。
      final response = await _client.post(
        '/login',
        body: {
          'loginType': _captchaEnabled ? 'password' : 'account_password',
          'username': _username.text.trim(),
          'password': _password.text,
          if (_captchaEnabled) 'code': _captcha.text.trim(),
          if (_captchaEnabled) 'uuid': _captchaUuid,
        },
      );
      final token = response['token']?.toString();
      if (token == null || token.isEmpty) {
        throw const ApiException('登录响应未包含令牌');
      }
      await _client.get('/getInfo', token: token);
      await _storage.write(key: _tokenKey, value: token);
      authenticated = true;
      if (mounted) setState(() => _authenticated = true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '保存登录状态失败，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && !authenticated && _captchaEnabled) {
      await _loadCaptcha();
    }
  }

  Widget _emailLoginForm() {
    final resendSeconds = _emailResendRemaining;
    final canSend =
        !_busy && !_emailCodeSending && _emailLooksValid && resendSeconds == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('enterprise-login-email'),
          controller: _email,
          enabled: !_busy,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          onChanged: _onEmailChanged,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: _loginInputDecoration(
            label: '邮箱',
            icon: Icons.mail_outline_rounded,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('enterprise-login-email-code'),
          controller: _emailCode,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.oneTimeCode],
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (_) => _login(),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration:
              _loginInputDecoration(
                label: '邮箱验证码',
                icon: Icons.pin_outlined,
              ).copyWith(
                counterText: '',
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 108,
                  maxWidth: 108,
                  minHeight: 48,
                ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: TextButton(
                    key: const ValueKey('enterprise-login-email-send'),
                    onPressed: canSend ? _sendEmailCode : null,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      textStyle: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontSize: 13),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _emailCodeSending
                            ? '发送中…'
                            : resendSeconds > 0
                            ? '${resendSeconds}s 后重发'
                            : '获取验证码',
                      ),
                    ),
                  ),
                ),
              ),
        ),
        if (_emailCodeSentTo != null) ...[
          const SizedBox(height: 8),
          const Text(
            '验证码已发送，5 分钟内有效；未收到可检查垃圾邮件后重新获取。',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ],
    );
  }

  Future<void> _logout() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final token = await _storage.read(key: _tokenKey);
      if (token != null && token.isNotEmpty) {
        try {
          await _client.post('/logout', token: token);
        } catch (_) {
          // 即使后端已使令牌失效，仍需清除本地登录状态。
        }
      }
      await _storage.delete(key: _tokenKey);
      if (mounted) {
        _password.clear();
        setState(() {
          _authenticated = false;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '退出失败，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && !_authenticated && _error == null) {
      await _loadCaptcha();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const EnterpriseLoginLayout(
        title: '正在连接工作台',
        subtitle: '正在检查企业账号登录状态',
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (_authenticated) {
      return widget.authenticatedBuilder(context, _logout);
    }
    if (_error != null &&
        _username.text.isEmpty &&
        !_busy &&
        !_sessionExpired) {
      return EnterpriseLoginLayout(
        title: '欢迎回来',
        subtitle: '登录后开启高效招聘与人才管理',
        child: EnterpriseLoginSurface(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.cloud_off_outlined,
                  color: AppColors.textMuted,
                  size: 36,
                ),
                const SizedBox(height: 16),
                _LoginError(message: _error!),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _restoreSession,
                  child: const Text('重试'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    setState(() => _error = null);
                    unawaited(_loadCaptcha());
                  },
                  child: const Text('使用其他账号登录'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: EnterpriseLoginLayout(
        title: '欢迎回来',
        subtitle: '登录后开启高效招聘与人才管理',
        footer: const _RegistrationPrompt(),
        child: EnterpriseLoginSurface(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.loginSky.withValues(alpha: .38),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      for (final emailMode in [true, false])
                        Expanded(
                          child: Semantics(
                            selected: _emailMode == emailMode,
                            child: TextButton(
                              key: ValueKey(
                                emailMode
                                    ? 'login-mode-email'
                                    : 'login-mode-password',
                              ),
                              onPressed: _busy
                                  ? null
                                  : () {
                                      FocusScope.of(context).unfocus();
                                      setState(() => _emailMode = emailMode);
                                    },
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                foregroundColor: _emailMode == emailMode
                                    ? AppColors.loginInk
                                    : AppColors.textMuted,
                                backgroundColor: _emailMode == emailMode
                                    ? AppColors.canvas
                                    : Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                              child: Text(
                                emailMode ? '邮箱登录' : '密码登录',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: _emailMode == emailMode
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (_emailMode)
                  _emailLoginForm()
                else
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          key: const ValueKey('enterprise-login-username'),
                          controller: _username,
                          enabled: !_busy,
                          onTapOutside: (_) =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          decoration: _loginInputDecoration(
                            label: '企业账号',
                            icon: Icons.person_outline_rounded,
                          ),
                          validator: (text) =>
                              text == null || text.trim().isEmpty
                              ? '请输入企业账号'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          key: const ValueKey('enterprise-login-password'),
                          controller: _password,
                          enabled: !_busy,
                          onTapOutside: (_) =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          obscureText: _obscurePassword,
                          textInputAction: _captchaEnabled
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onFieldSubmitted: (_) {
                            if (!_captchaEnabled) unawaited(_login());
                          },
                          autofillHints: const [AutofillHints.password],
                          decoration:
                              _loginInputDecoration(
                                label: '密码',
                                icon: Icons.lock_outline_rounded,
                              ).copyWith(
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                                  onPressed: _busy
                                      ? null
                                      : () => setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    color: AppColors.textMuted,
                                    size: 22,
                                  ),
                                ),
                              ),
                          validator: (text) =>
                              text == null || text.isEmpty ? '请输入密码' : null,
                        ),
                        if (_captchaEnabled &&
                            !_captchaLoading &&
                            _captchaError == null) ...[
                          const SizedBox(height: 16),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final compact =
                                  constraints.maxWidth < 320 ||
                                  MediaQuery.textScalerOf(context).scale(1) >
                                      1.3;
                              final input = TextFormField(
                                key: const ValueKey('enterprise-login-captcha'),
                                controller: _captcha,
                                enabled: !_busy,
                                onTapOutside: (_) => FocusManager
                                    .instance
                                    .primaryFocus
                                    ?.unfocus(),
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _login(),
                                decoration: _loginInputDecoration(
                                  label: '图形验证码',
                                  icon: Icons.verified_user_outlined,
                                ),
                                validator: (text) =>
                                    text == null || text.trim().isEmpty
                                    ? '请输入图形验证码'
                                    : null,
                              );
                              final image = Semantics(
                                button: true,
                                label: '刷新图形验证码',
                                child: Tooltip(
                                  message: '点击刷新图形验证码',
                                  child: Material(
                                    color: AppColors.canvas,
                                    shape: RoundedRectangleBorder(
                                      side: const BorderSide(
                                        color: AppColors.loginBorder,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      key: const ValueKey(
                                        'enterprise-login-captcha-refresh',
                                      ),
                                      onTap: _busy ? null : _loadCaptcha,
                                      child: SizedBox(
                                        width: 116,
                                        height: 56,
                                        child: Image.memory(
                                          _captchaBytes!,
                                          fit: BoxFit.contain,
                                          excludeFromSemantics: true,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                              if (compact) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    input,
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: image,
                                    ),
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: input),
                                  const SizedBox(width: 12),
                                  image,
                                ],
                              );
                            },
                          ),
                        ],
                        if (_captchaLoading) ...[
                          const SizedBox(height: 16),
                          const LinearProgressIndicator(),
                          const SizedBox(height: 8),
                          const Text(
                            '正在加载登录验证…',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        if (_captchaError != null) ...[
                          const SizedBox(height: 16),
                          _LoginError(message: _captchaError!),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              key: const ValueKey(
                                'enterprise-login-captcha-retry',
                              ),
                              onPressed: _loadCaptcha,
                              icon: const Icon(Icons.refresh, size: 18),
                              label: const Text('重新加载验证码'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                _LoginAgreement(
                  agreed: _agreed,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _agreed = value;
                          _agreementRequired = false;
                        }),
                ),
                if (_agreementRequired) ...[
                  const SizedBox(height: 8),
                  const _LoginError(message: '请先阅读并同意《用户协议》和《隐私政策》'),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  _LoginError(message: _error!),
                ],
                const SizedBox(height: 8),
                EnterpriseLoginButton(
                  buttonKey: const ValueKey('enterprise-login-submit'),
                  onPressed: _busy
                      ? null
                      : (_emailMode
                            ? _login
                            : (_captchaLoading || _captchaError != null
                                  ? null
                                  : _login)),
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('登录'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginCheckbox extends StatelessWidget {
  const _LoginCheckbox({
    required this.checkboxKey,
    required this.value,
    required this.onChanged,
  });

  final Key checkboxKey;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 44,
    height: 44,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Center(
        child: Transform.scale(
          scale: .8,
          child: Checkbox(
            key: checkboxKey,
            value: value,
            activeColor: AppColors.interactive,
            checkColor: AppColors.canvas,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            side: const BorderSide(color: AppColors.textMuted, width: 1.5),
            onChanged: onChanged == null
                ? null
                : (selected) => onChanged!(selected ?? false),
          ),
        ),
      ),
    ),
  );
}

class _RegistrationPrompt extends StatelessWidget {
  const _RegistrationPrompt();

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    children: [
      const Text(
        '还没有账号？',
        style: TextStyle(color: AppColors.textMuted, fontSize: 14),
      ),
      TextButton(
        key: const ValueKey('enterprise-login-register'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const EnterpriseRegisterPage()),
        ),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.interactive,
          textStyle: Theme.of(context).textTheme.labelLarge
              ?.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        child: const Text('立即注册'),
      ),
    ],
  );
}

class _LoginAgreement extends StatelessWidget {
  const _LoginAgreement({required this.agreed, required this.onChanged});

  final bool agreed;
  final ValueChanged<bool>? onChanged;

  void _open(BuildContext context, LegalDocument document) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: ValueKey('login-legal-${document.title}'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
        actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              document.title,
              style: const TextStyle(
                color: AppColors.loginInk,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '更新日期：${document.updatedAt}',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  document.introduction,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                    height: 1.65,
                  ),
                ),
                for (final section in document.sections) ...[
                  const SizedBox(height: 18),
                  Text(
                    section.heading,
                    style: const TextStyle(
                      color: AppColors.loginInk,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final paragraph in section.paragraphs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        paragraph,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          height: 1.7,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('legal-document-close'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('我知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      _LoginCheckbox(
        checkboxKey: const ValueKey('enterprise-login-agreement'),
        value: agreed,
        onChanged: onChanged,
      ),
      Expanded(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              '我已阅读并同意',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            TextButton(
              key: const ValueKey('enterprise-login-user-agreement'),
              onPressed: () => _open(context, userAgreement),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 0),
                foregroundColor: AppColors.interactive,
                textStyle: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontSize: 12),
              ),
              child: const Text('《用户协议》'),
            ),
            const Text(
              '和',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            TextButton(
              key: const ValueKey('enterprise-login-privacy'),
              onPressed: () => _open(context, privacyPolicy),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 0),
                foregroundColor: AppColors.interactive,
                textStyle: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontSize: 12),
              ),
              child: const Text('《隐私政策》'),
            ),
          ],
        ),
      ),
    ],
  );
}

InputDecoration _loginInputDecoration({
  required String label,
  required IconData icon,
}) => InputDecoration(
  labelText: label,
  labelStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
  prefixIcon: Icon(icon, color: AppColors.brand, size: 22),
  filled: true,
  fillColor: AppColors.canvas.withValues(alpha: .7),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AppColors.loginBorder),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AppColors.loginBlue, width: 1.5),
  ),
);

class _LoginError extends StatelessWidget {
  const _LoginError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.error.withValues(alpha: .15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.error,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
