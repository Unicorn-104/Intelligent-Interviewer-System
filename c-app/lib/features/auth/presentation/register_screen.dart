import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/login_visuals.dart';
import '../domain/auth_email.dart';
import 'auth_agreement_row.dart';
import 'auth_controller.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.controller});

  final AuthController controller;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _emailFieldKey = GlobalKey<FormFieldState<String>>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  DateTime? _resendAfter;
  String? _sentTo;
  String? _error;
  String? _sendError;
  Timer? _timer;
  bool _sending = false;
  bool _submitting = false;
  bool _agreed = false;
  bool _showPassword = false;
  bool _showConfirmation = false;

  bool get _busy => _sending || _submitting;
  bool get _codeSent => _sentTo != null && _sentTo == _address;
  String get _address => _email.text.trim().toLowerCase();
  int get _seconds => _resendAfter == null
      ? 0
      : (_resendAfter!.difference(DateTime.now()).inMilliseconds / 1000)
            .ceil()
            .clamp(0, 60);

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || (_codeSent && _seconds > 0)) return;
    if (!_emailFieldKey.currentState!.validate()) return;

    final address = _address;
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      await widget.controller.sendRegistrationCode(address);
      if (!mounted) return;
      _timer?.cancel();
      _code.clear();
      setState(() {
        _sentTo = address;
        _resendAfter = DateTime.now().add(const Duration(seconds: 60));
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_seconds == 0) timer.cancel();
        setState(() {});
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _sendError = error.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_agreed) {
      setState(() => _error = '请先阅读并同意用户协议和隐私政策');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.registerEmail(
        email: _address,
        emailCode: _code.text,
        password: _password.text,
      );
      if (mounted) Navigator.of(context).pop(_address);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: LoginPageArtwork()),
            ),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Theme(
                    data: loginFormTheme(context),
                    child: Form(
                      key: _form,
                      child: AutofillGroup(
                        child: ListView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                onPressed: _busy ? null : _backToHome,
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.brandDeep,
                                  minimumSize: const Size(0, 44),
                                ),
                                icon: const Icon(Icons.arrow_back, size: 22),
                                label: const Text('返回首页'),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                              child: LoginBrandHeader(),
                            ),
                            const Padding(
                              padding: EdgeInsets.fromLTRB(8, 16, 8, 12),
                              child: LoginWelcomeHero.registration(),
                            ),
                            LoginFormPanel(child: _buildForm()),
                            const SizedBox(height: 10),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text(
                                  '已有账号？',
                                  style: TextStyle(
                                    color: Color(0xFF6B7E9B),
                                    fontSize: 13,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => Navigator.maybePop(context),
                                  child: const Text('立即登录'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _backToHome() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Widget _buildForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _emailField(),
      const SizedBox(height: 12),
      ..._verificationFields(),
      const SizedBox(height: 8),
      AuthAgreementRow(
        agreed: _agreed,
        onChanged: _busy
            ? null
            : (value) {
                setState(() {
                  _agreed = value;
                  _error = null;
                });
              },
        onOpen: (title) => showAuthPolicy(context, title),
      ),
      if (_error case final message?) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(message, style: const TextStyle(color: AppColors.red)),
        ),
      ],
      const SizedBox(height: 12),
      LoginSubmitButton(
        onPressed: _busy ? null : _submit,
        busy: _submitting,
        label: '注册',
      ),
    ],
  );

  Widget _emailField() => _RegisterInput(
    fieldKey: _emailFieldKey,
    controller: _email,
    icon: Icons.mail_outline_rounded,
    hint: '请输入邮箱',
    enabled: !_busy,
    keyboardType: TextInputType.emailAddress,
    textInputAction: TextInputAction.next,
    autofillHints: const [AutofillHints.email],
    autocorrect: false,
    validator: (_) => validateAuthEmail(_address),
    onChanged: (_) {
      if (!_codeSent) _code.clear();
      setState(() {
        _error = null;
        _sendError = null;
      });
    },
  );

  List<Widget> _verificationFields() => [
    _RegisterInput(
      fieldKey: const ValueKey('registration-code'),
      controller: _code,
      icon: Icons.verified_user_outlined,
      hint: '请输入 6 位验证码',
      enabled: !_busy,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.oneTimeCode],
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      suffix: TextButton(
        onPressed: _busy || (_codeSent && _seconds > 0) ? null : _send,
        style: TextButton.styleFrom(
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        child: Text(
          _sending
              ? '发送中'
              : _codeSent && _seconds > 0
              ? '$_seconds 秒后重发'
              : _codeSent
              ? '重新发送'
              : '获取验证码',
        ),
      ),
      validator: (value) => value?.length == 6 ? null : '请输入 6 位邮箱验证码',
    ),
    if (_sendError != null || _codeSent) ...[
      const SizedBox(height: 7),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          liveRegion: true,
          child: Text(
            _sendError ?? '验证码已发送，请查收邮件',
            style: TextStyle(
              color: _sendError == null ? AppColors.bodySoft : AppColors.red,
              fontSize: 12,
            ),
          ),
        ),
      ),
    ],
    const SizedBox(height: 12),
    _RegisterInput(
      fieldKey: const ValueKey('registration-password'),
      icon: Icons.lock_outline_rounded,
      hint: '设置密码（5–20 个字符）',
      controller: _password,
      enabled: !_busy,
      obscureText: !_showPassword,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.newPassword],
      suffix: _visibilityButton(
        _showPassword,
        () => setState(() => _showPassword = !_showPassword),
      ),
      validator: (value) {
        final length = value?.length ?? 0;
        return length >= 5 && length <= 20 ? null : '请输入 5–20 个字符的密码';
      },
    ),
    const SizedBox(height: 12),
    _RegisterInput(
      fieldKey: const ValueKey('registration-confirm-password'),
      icon: Icons.lock_outline_rounded,
      hint: '确认密码',
      controller: _confirmation,
      enabled: !_busy,
      obscureText: !_showConfirmation,
      textInputAction: TextInputAction.done,
      suffix: _visibilityButton(
        _showConfirmation,
        () => setState(() => _showConfirmation = !_showConfirmation),
      ),
      validator: (value) => value == _password.text && value?.isNotEmpty == true
          ? null
          : '两次输入的密码不一致',
      onFieldSubmitted: (_) => _submit(),
    ),
  ];

  Widget _visibilityButton(bool visible, VoidCallback toggle) => IconButton(
    tooltip: visible ? '隐藏密码' : '显示密码',
    onPressed: _busy ? null : toggle,
    icon: Icon(
      visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      size: 20,
    ),
  );
}

class _RegisterInput extends StatelessWidget {
  const _RegisterInput({
    required this.fieldKey,
    required this.icon,
    required this.controller,
    required this.hint,
    required this.enabled,
    this.autocorrect = true,
    this.autofillHints,
    this.onChanged,
    this.onFieldSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.obscureText = false,
    this.suffix,
    this.validator,
  });

  final Key fieldKey;
  final IconData icon;
  final TextEditingController controller;
  final String hint;
  final bool enabled;
  final bool autocorrect;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final Widget? suffix;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: fieldKey,
    controller: controller,
    enabled: enabled,
    autocorrect: autocorrect,
    autofillHints: autofillHints,
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    inputFormatters: inputFormatters,
    obscureText: obscureText,
    validator: validator,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    onChanged: onChanged,
    onFieldSubmitted: onFieldSubmitted,
    style: const TextStyle(color: AppColors.body, fontSize: 15),
    decoration: InputDecoration(
      prefixIcon: Icon(icon, size: 20),
      hintText: hint,
      suffixIcon: suffix,
    ),
  );
}
