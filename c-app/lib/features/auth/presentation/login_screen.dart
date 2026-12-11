import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_exception.dart';
import '../../../theme/app_theme.dart';
import '../domain/auth_email.dart';
import '../../../widgets/login_visuals.dart';
import 'auth_agreement_row.dart';
import 'auth_controller.dart';
import 'register_screen.dart';

enum _LoginMode { emailCode, password }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller});

  final AuthController controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _captchaController = TextEditingController();
  final _emailController = TextEditingController();
  final _emailCodeController = TextEditingController();

  _LoginMode _mode = _LoginMode.password;
  bool _obscurePassword = true;
  bool _agreed = false;
  bool _sendingEmailCode = false;
  String? _sentTo;
  DateTime? _resendAfter;
  Timer? _resendTimer;

  String get _address => _emailController.text.trim().toLowerCase();
  int get _resendSeconds => _resendAfter == null || _sentTo != _address
      ? 0
      : (_resendAfter!.difference(DateTime.now()).inMilliseconds / 1000)
            .ceil()
            .clamp(0, 60);

  @override
  void initState() {
    super.initState();
    if (widget.controller.autoLoadCaptcha) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.controller.refreshCaptcha();
      });
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _usernameController.dispose();
    _passwordController.dispose();
    _captchaController.dispose();
    _emailController.dispose();
    _emailCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: LoginPageArtwork()),
          ),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: TextButton.icon(
                      key: const ValueKey('login-back-home'),
                      onPressed: _backToHome,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF112952),
                        minimumSize: const Size(0, 44),
                      ),
                      icon: const Icon(Icons.arrow_back, size: 22),
                      label: const Text('返回首页'),
                    ),
                  ),
                ),
                Expanded(
                  child: Theme(
                    data: loginFormTheme(context),
                    child: ListenableBuilder(
                      listenable: widget.controller,
                      builder: (context, _) => SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const LoginBrandHeader(),
                                const SizedBox(height: 18),
                                const LoginWelcomeHero(),
                                const SizedBox(height: 18),
                                LoginFormPanel(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _LoginTabs(
                                        mode: _mode,
                                        onChanged: (mode) {
                                          if (widget.controller.busy ||
                                              _sendingEmailCode) {
                                            return;
                                          }
                                          if (mode == _LoginMode.emailCode &&
                                              _emailController.text.isEmpty &&
                                              validateAuthEmail(
                                                    _usernameController.text,
                                                  ) ==
                                                  null) {
                                            _emailController.text =
                                                _usernameController.text.trim();
                                          }
                                          widget.controller.clearError();
                                          setState(() => _mode = mode);
                                        },
                                      ),
                                      const SizedBox(height: 20),
                                      AnimatedSwitcher(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        child: _mode == _LoginMode.password
                                            ? _buildPasswordForm()
                                            : _buildEmailCodeForm(),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Text(
                                      '还没有账号？',
                                      style: TextStyle(
                                        color: Color(0xFF6B7E9B),
                                        fontSize: 13,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: widget.controller.busy
                                          ? null
                                          : _openRegistration,
                                      child: const Text('立即注册'),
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
        ],
      ),
    );
  }

  Future<void> _openRegistration() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final account = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => RegisterScreen(controller: widget.controller),
      ),
    );
    if (!mounted || account == null) return;

    widget.controller.clearError();
    _usernameController.text = account;
    _emailController.text = account;
    _emailCodeController.clear();
    _passwordController.clear();
    _captchaController.clear();
    setState(() => _mode = _LoginMode.password);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('注册成功，请使用邮箱和密码登录')));
    if (widget.controller.autoLoadCaptcha) {
      await widget.controller.refreshCaptcha();
    }
  }

  void _backToHome() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Widget _buildPasswordForm() {
    final captcha = widget.controller.captcha;
    return Form(
      key: _formKey,
      child: Column(
        key: const ValueKey('password-form'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _usernameController,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(
              labelText: '邮箱 / 手机号 / 登录账号',
              hintText: '请输入登录账号',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) return '请输入登录账号';
              if (value.trim().length < 2) return '登录账号格式不正确';
              return null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            textInputAction: captcha?.enabled == true
                ? TextInputAction.next
                : TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onFieldSubmitted: (_) {
              if (captcha?.enabled != true) _submitPassword();
            },
            decoration: InputDecoration(
              labelText: '密码',
              hintText: '请输入登录密码',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return '请输入登录密码';
              if (value.length < 5) return '密码长度不能少于 5 位';
              return null;
            },
          ),
          if (captcha?.enabled == true) ...[
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _captchaController,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submitPassword(),
                    decoration: const InputDecoration(
                      labelText: '图形验证码',
                      hintText: '请输入验证码',
                      prefixIcon: Icon(Icons.verified_user_outlined),
                    ),
                    validator: (value) =>
                        value == null || value.trim().isEmpty ? '请输入验证码' : null,
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: MediaQuery.sizeOf(context).width < 360 ? 92 : 116,
                  height: 50,
                  child: Material(
                    color: AppColors.canvas,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: Color(0xFFE6EDF8)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: widget.controller.busy
                          ? null
                          : widget.controller.refreshCaptcha,
                      child: captcha?.imageBytes == null
                          ? const Center(
                              child: Icon(
                                Icons.refresh,
                                color: AppColors.interactive,
                              ),
                            )
                          : Image.memory(
                              captcha!.imageBytes!,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (widget.controller.errorMessage != null) ...[
            const SizedBox(height: 14),
            _ErrorBanner(message: widget.controller.errorMessage!),
          ],
          const SizedBox(height: 8),
          AuthAgreementRow(
            agreed: _agreed,
            onChanged: (value) => setState(() => _agreed = value),
            onOpen: (title) => showAuthPolicy(context, title),
          ),
          const SizedBox(height: 16),
          LoginSubmitButton(
            onPressed: widget.controller.busy ? null : _submitPassword,
            busy: widget.controller.busy,
          ),
        ],
      ),
    );
  }

  Widget _buildEmailCodeForm() {
    final busy = _sendingEmailCode || widget.controller.busy;
    return AutofillGroup(
      key: const ValueKey('email-code-form'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _emailController,
            enabled: !busy,
            onChanged: (_) {
              _emailCodeController.clear();
              widget.controller.clearError();
              setState(() {});
            },
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: '邮箱',
              hintText: '请输入邮箱',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _emailCodeController,
            enabled: !busy,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            onSubmitted: (_) => _submitEmailCode(),
            decoration: InputDecoration(
              labelText: '请输入 6 位验证码',
              prefixIcon: const Icon(Icons.verified_user_outlined),
              suffixIcon: TextButton(
                onPressed: busy || _resendSeconds > 0 ? null : _sendEmailCode,
                child: Text(
                  _sendingEmailCode
                      ? '发送中'
                      : _resendSeconds > 0
                      ? '$_resendSeconds 秒后重发'
                      : '获取验证码',
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (widget.controller.errorMessage case final message?) ...[
            _ErrorBanner(message: message),
            const SizedBox(height: 12),
          ],
          LoginSubmitButton(
            onPressed: busy ? null : _submitEmailCode,
            busy: widget.controller.busy,
            label: '验证',
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: _showEmailCodeHelp,
              child: const Text('收不到验证码？'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendEmailCode() async {
    if (_sendingEmailCode || widget.controller.busy || _resendSeconds > 0) {
      return;
    }
    final address = _address;
    if (validateAuthEmail(address) case final error?) {
      _showNotReady(error);
      return;
    }
    widget.controller.clearError();
    setState(() => _sendingEmailCode = true);
    try {
      await widget.controller.sendLoginEmailCode(address);
      if (!mounted) return;
      _resendTimer?.cancel();
      setState(() {
        _sentTo = address;
        _resendAfter = DateTime.now().add(const Duration(seconds: 60));
        _emailCodeController.clear();
      });
      _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_resendAfter!.isBefore(DateTime.now())) timer.cancel();
        setState(() {});
      });
      _showNotReady('若该邮箱可用于登录，验证码将发送到你的收件箱。');
    } on ApiException catch (error) {
      if (mounted) _showNotReady(error.message);
    } finally {
      if (mounted) setState(() => _sendingEmailCode = false);
    }
  }

  Future<void> _submitEmailCode() async {
    if (_sendingEmailCode || widget.controller.busy) return;
    if (validateAuthEmail(_address) case final error?) {
      _showNotReady(error);
      return;
    }
    if (_emailCodeController.text.length != 6) {
      _showNotReady('请输入 6 位验证码');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final success = await widget.controller.signInWithEmailCode(
      _address,
      _emailCodeController.text,
    );
    if (mounted && success) _finishLogin();
  }

  void _showEmailCodeHelp() {
    FocusManager.instance.primaryFocus?.unfocus();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('收不到验证码？'),
        content: const Text('请确认邮箱填写正确，并检查垃圾邮件。倒计时结束后可以重新获取验证码，也可以使用密码登录。'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              widget.controller.clearError();
              setState(() => _mode = _LoginMode.password);
            },
            child: const Text('去密码登录'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitPassword() async {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.controller.clearError();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_agreed) {
      _showNotReady('请先阅读并同意用户协议和隐私政策');
      return;
    }

    final success = await widget.controller.signIn(
      username: _usernameController.text,
      password: _passwordController.text,
      captchaCode: _captchaController.text,
    );
    if (mounted && success) _finishLogin();
  }

  void _finishLogin() {
    TextInput.finishAutofillContext();
    // 游客从首页进入登录页时，登录成功后关闭覆盖层，回到已登录首页。
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _showNotReady(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _LoginTabs extends StatelessWidget {
  const _LoginTabs({required this.mode, required this.onChanged});

  final _LoginMode mode;
  final ValueChanged<_LoginMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5FB),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: _LoginTab(
              label: '验证码登录',
              selected: mode == _LoginMode.emailCode,
              onTap: () => onChanged(_LoginMode.emailCode),
            ),
          ),
          Expanded(
            child: _LoginTab(
              label: '密码登录',
              selected: mode == _LoginMode.password,
              onTap: () => onChanged(_LoginMode.password),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginTab extends StatelessWidget {
  const _LoginTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.canvas : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected
                  ? const Color(0xFF0069FF)
                  : const Color(0xFF6B7E9B),
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0F2),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AppColors.red, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.red, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
