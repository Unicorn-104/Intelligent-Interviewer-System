import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../theme/app_theme.dart';
import '../login/enterprise_login_visuals.dart';
import '../profile/company_industry_picker_page.dart';
import '../profile/data/business_license.dart';
import '../profile/data/company_logo.dart';
import '../profile/widgets/avatar_preview_page.dart';
import 'data/enterprise_register_api.dart';

typedef RegisterSubmit = Future<void> Function(
  Map<String, Object?> body,
  CompanyLogo? license,
);

/// 企业端自助入驻：公告/协议 → 企业信息 → 资质材料 → 经办人账号。
class EnterpriseRegisterPage extends StatefulWidget {
  const EnterpriseRegisterPage({
    super.key,
    this.api,
    this.loadCaptcha,
    this.pickLicense,
    this.captureLicense,
    this.submit,
    this.sendEmailCode,
  });

  final EnterpriseRegisterApi? api;
  final Future<RegisterCaptcha> Function()? loadCaptcha;
  final Future<CompanyLogo?> Function()? pickLicense;
  final Future<CompanyLogo?> Function()? captureLicense;
  final RegisterSubmit? submit;
  final Future<void> Function(String email)? sendEmailCode;

  @override
  State<EnterpriseRegisterPage> createState() => _EnterpriseRegisterPageState();
}

class _EnterpriseRegisterPageState extends State<EnterpriseRegisterPage> {
  static const _stepCount = 4;
  static const _agreementSeconds = 5;

  final _pages = PageController();
  final _companyForm = GlobalKey<FormState>();
  final _accountForm = GlobalKey<FormState>();

  final _companyName = TextEditingController();
  final _creditCode = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  final _contactName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _emailCode = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _captcha = TextEditingController();

  EnterpriseRegisterApi? _ownedApi;
  Timer? _agreementTimer;
  Timer? _emailResendTimer;

  var _step = 0;
  var _agreementLeft = _agreementSeconds;
  var _industry = '';
  var _companySize = '';
  CompanyLogo? _license;
  var _submitting = false;
  var _obscurePassword = true;
  var _obscureConfirm = true;
  var _captchaLoading = false;
  var _captchaLoaded = false;
  var _captchaEnabled = false;
  var _captchaRequest = 0;
  String? _captchaUuid;
  Uint8List? _captchaBytes;
  String? _captchaError;
  var _emailCodeSending = false;
  var _emailResendSeconds = 0;
  String? _emailCodeSentTo;

  EnterpriseRegisterApi get _api =>
      widget.api ?? (_ownedApi ??= EnterpriseRegisterApi());

  @override
  void initState() {
    super.initState();
    _agreementTimer = Timer.periodic(
      const Duration(seconds: 1),
      _tickAgreement,
    );
  }

  @override
  void dispose() {
    _agreementTimer?.cancel();
    _emailResendTimer?.cancel();
    _pages.dispose();
    _companyName.dispose();
    _creditCode.dispose();
    _city.dispose();
    _address.dispose();
    _contactName.dispose();
    _phone.dispose();
    _email.dispose();
    _emailCode.dispose();
    _username.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _captcha.dispose();
    _ownedApi?.close();
    super.dispose();
  }

  void _tickAgreement(Timer timer) {
    if (!mounted) {
      timer.cancel();
      return;
    }
    final next = _agreementLeft <= 1 ? 0 : _agreementLeft - 1;
    if (next != _agreementLeft) {
      setState(() => _agreementLeft = next);
    }
    if (next <= 0) timer.cancel();
  }

  String get _normalizedEmail => _email.text.trim().toLowerCase();
  bool get _emailLooksValid =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_normalizedEmail);
  int get _emailResendRemaining =>
      _emailCodeSentTo == _normalizedEmail ? _emailResendSeconds : 0;

  void _onRegisterEmailChanged(String value) {
    final normalized = value.trim().toLowerCase();
    if (_emailCodeSentTo != null && _emailCodeSentTo != normalized) {
      _emailResendTimer?.cancel();
      _emailCode.clear();
      _emailCodeSentTo = null;
      _emailResendSeconds = 0;
    }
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

  Future<void> _sendRegisterEmailCode() async {
    if (_emailCodeSending) return;
    if (!_emailLooksValid) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先输入有效邮箱地址')));
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _emailCodeSending = true);
    try {
      final sender = widget.sendEmailCode ?? _api.sendEmailCode;
      await sender(_normalizedEmail);
      if (!mounted) return;
      setState(() {
        _emailCodeSentTo = _normalizedEmail;
        _emailResendSeconds = 60;
      });
      _startEmailResendTimer();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('验证码已发送，请查收邮箱')));
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('验证码发送失败，请稍后重试')));
      }
    } finally {
      if (mounted) setState(() => _emailCodeSending = false);
    }
  }

  void _goToStep(int step) {
    if (step == _step || step < 0 || step >= _stepCount) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _step = step);
    if (_pages.hasClients) {
      _pages.animateToPage(
        step,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
    if (step == 3 && !_captchaLoaded && !_captchaLoading) {
      unawaited(_loadCaptcha());
    }
  }

  void _back() {
    if (_submitting) return;
    if (_step == 0) {
      Navigator.of(context).pop();
    } else {
      _goToStep(_step - 1);
    }
  }

  void _nextCompany() {
    if (!_companyForm.currentState!.validate()) return;
    _goToStep(2);
  }

  Future<void> _pickIndustry() async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CompanyIndustryPickerPage(
          initialIndustry: _industry,
          onSubmit: (industry) async => null,
        ),
      ),
    );
    if (!mounted || value == null || value.trim().isEmpty) return;
    setState(() => _industry = value.trim());
  }

  Future<void> _pickCompanySize() async {
    const options = [
      '0-20人',
      '20-99人',
      '100-499人',
      '500-999人',
      '1000-9999人',
      '10000人以上',
    ];
    final value = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.hairline,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            '企业规模',
            style: TextStyle(
              color: AppColors.ink,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          for (final option in options)
            ListTile(
              key: Key('register-size-$option'),
              title: Text(
                option,
                style: const TextStyle(color: AppColors.body, fontSize: 15),
              ),
              trailing: option == _companySize
                  ? const Icon(
                      Icons.check_rounded,
                      color: AppColors.interactive,
                      size: 20,
                    )
                  : null,
              onTap: () => Navigator.pop(context, option),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
    if (mounted && value != null) setState(() => _companySize = value);
  }

  Future<void> _chooseLicense() async {
    final source = await showModalBottomSheet<AvatarPickSource>(
      context: context,
      useSafeArea: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (sheetContext) => _SourceSheet(
        onCamera: () => Navigator.pop(sheetContext, AvatarPickSource.camera),
        onGallery: () => Navigator.pop(sheetContext, AvatarPickSource.gallery),
      ),
    );
    if (source == null || !mounted) return;
    await _pickLicense(source);
  }

  Future<void> _pickLicense(AvatarPickSource source) async {
    try {
      final image = source == AvatarPickSource.camera
          ? await (widget.captureLicense ?? captureBusinessLicense)()
          : await (widget.pickLicense ?? pickBusinessLicense)();
      if (image == null || !mounted) return;
      setState(() => _license = image);
    } catch (error) {
      if (!mounted) return;
      showCompactError(context, _messageFor(error, fallback: '营业执照选择失败，请重试'));
    }
  }

  void _showLicensePreview() {
    final bytes = _license?.bytes;
    if (bytes == null) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (context) => Dialog(
        insetPadding: EdgeInsets.zero,
        backgroundColor: Colors.black,
        child: SizedBox.expand(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  ),
                ),
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadCaptcha() async {
    final request = ++_captchaRequest;
    setState(() {
      _captchaLoading = true;
      _captchaError = null;
      _captchaBytes = null;
      _captchaUuid = null;
      _captcha.clear();
    });
    try {
      final result = await (widget.loadCaptcha ?? _api.loadCaptcha)();
      if (!mounted || request != _captchaRequest) return;
      setState(() {
        _captchaLoaded = true;
        _captchaEnabled = result.enabled;
        _captchaUuid = result.uuid;
        _captchaBytes = result.bytes;
      });
    } catch (error) {
      if (!mounted || request != _captchaRequest) return;
      setState(
        () => _captchaError = _messageFor(error, fallback: '验证码加载失败，请重试'),
      );
    } finally {
      if (mounted && request == _captchaRequest) {
        setState(() => _captchaLoading = false);
      }
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_accountForm.currentState!.validate()) return;
    final license = _license;
    if (license == null) {
      showCompactError(context, '请上传营业执照');
      return;
    }
    if (_captchaLoading || _captchaError != null) {
      showCompactError(context, '请先完成图形验证码');
      return;
    }
    setState(() => _submitting = true);
    try {
      final body = <String, Object?>{
        'companyName': _companyName.text.trim(),
        'creditCode': _creditCode.text.trim(),
        'industry': _industry,
        'city': _city.text.trim(),
        'companySize': _companySize,
        'address': _address.text.trim(),
        'contactName': _contactName.text.trim(),
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        if (_email.text.trim().isNotEmpty) 'emailCode': _emailCode.text.trim(),
        'username': _username.text.trim(),
        'password': _password.text,
        'clientType': 'eapp',
        if (_captchaEnabled) 'code': _captcha.text.trim(),
        if (_captchaEnabled) 'uuid': _captchaUuid,
      };
      final submit = widget.submit;
      if (submit != null) {
        await submit(body, license);
      } else {
        await _api.submit(body, license);
      }
      if (!mounted) return;
      await _showSuccess();
    } catch (error) {
      if (!mounted) return;
      showCompactError(context, _messageFor(error, fallback: '注册失败，请稍后重试'));
      if (_captchaEnabled) unawaited(_loadCaptcha());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showSuccess() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        key: const Key('register-success'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: AppColors.success,
              size: 24,
            ),
            SizedBox(width: 8),
            Text('入驻申请已提交'),
          ],
        ),
        content: const Text(
          '平台将在 1–3 个工作日内完成审核，审核通过后可使用该账号登录企业端。',
          style: TextStyle(height: 1.6),
        ),
        actions: [
          FilledButton(
            key: const Key('register-success-back'),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('返回登录'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  String _messageFor(Object error, {required String fallback}) =>
      switch (error) {
        ApiException() => error.message,
        FormatException() => error.message,
        _ => fallback,
      };

  bool get _canContinue {
    if (_submitting) return false;
    return switch (_step) {
      0 => _agreementLeft <= 0,
      1 => true,
      2 => _license != null,
      3 => !_submitting && !_captchaLoading && _captchaError == null,
      _ => false,
    };
  }

  String get _buttonLabel => switch (_step) {
    0 => _agreementLeft > 0 ? '请阅读 $_agreementLeft s' : '同意并继续',
    1 => '下一步',
    2 => '下一步',
    3 => _submitting ? '提交中…' : '提交入驻申请',
    _ => '下一步',
  };

  void _handlePrimary() {
    switch (_step) {
      case 0:
        _goToStep(1);
        break;
      case 1:
        _nextCompany();
        break;
      case 2:
        if (_license != null) _goToStep(3);
        break;
      case 3:
        unawaited(_submit());
        break;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == 0 && !_submitting,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      _back();
    },
    child: Scaffold(
      backgroundColor: AppColors.loginBackground,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          const Positioned.fill(child: _RegisterBackdrop()),
          SafeArea(
            child: Column(
              children: [
                _RegisterTopBar(
                  step: _step,
                  onBack: _submitting ? null : _back,
                ),
                _StepProgress(step: _step),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _agreementStep(),
                      _companyStep(),
                      _qualificationStep(),
                      _accountStep(),
                    ],
                  ),
                ),
                _registerButton(),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _registerButton() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
    child: EnterpriseLoginButton(
      buttonKey: const Key('register-primary'),
      onPressed: _canContinue ? _handlePrimary : null,
      child: Text(_buttonLabel),
    ),
  );

  Widget _agreementStep() => ListView(
    key: const Key('register-agreement-page'),
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
    children: [
      const Text(
        '入驻前请先阅读以下内容',
        style: TextStyle(
          color: AppColors.loginInk,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        '提交企业信息即表示你同意平台对企业资质进行审核。',
        style: TextStyle(color: AppColors.homeMuted, fontSize: 13, height: 1.6),
      ),
      const SizedBox(height: 16),
      _AgreementCard(
        icon: Icons.campaign_outlined,
        title: '入驻公告',
        paragraphs: const [
          '1. 企业入驻需提交真实、有效的企业名称、统一社会信用代码及营业执照等资质材料。',
          '2. 平台将在 1–3 个工作日内完成审核。审核期间请保持经办人手机号畅通，如需补充材料，平台会通过该手机号联系。',
          '3. 同一企业请勿重复提交入驻申请；企业名称、执照信息不一致时，平台有权退回申请。',
          '4. 审核通过后，经办人账号将获得企业管理员权限；请妥善保管账号密码，不得转借他人使用。',
        ],
      ),
      const SizedBox(height: 12),
      _AgreementCard(
        icon: Icons.description_outlined,
        title: '服务协议',
        paragraphs: const [
          '1. 你承诺依法开展招聘活动，发布的岗位、企业介绍及资质材料真实、准确，不发布虚假、歧视性或违法信息。',
          '2. 平台仅提供招聘信息展示、沟通与面试工具，不参与企业与求职者之间的劳动关系及薪酬约定。',
          '3. 企业应妥善保护求职者个人信息，仅在招聘目的范围内使用，不得出售、泄露或用于其他用途。',
          '4. 如发现企业存在虚假招聘、收取费用、侵犯求职者权益等行为，平台有权暂停或终止服务，并保留追究责任的权利。',
          '5. 平台会按隐私政策保护企业资料；营业执照仅用于资质审核，不展示在求职者看到的企业主页及岗位详情中。',
        ],
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          const Icon(
            Icons.lock_outline_rounded,
            size: 15,
            color: AppColors.homeMuted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _agreementLeft > 0
                  ? '请完整阅读，$_agreementLeft 秒后可继续'
                  : '已阅读完毕，可以继续填写企业信息',
              style: TextStyle(
                color: _agreementLeft > 0
                    ? AppColors.homeMuted
                    : AppColors.interactive,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _companyStep() => Form(
    key: _companyForm,
    child: ListView(
      key: const Key('register-company-page'),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      children: [
        const Text(
          '企业基础信息',
          style: TextStyle(
            color: AppColors.loginInk,
            fontSize: 22,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '请按营业执照内容填写，带 * 为必填项。',
          style: TextStyle(
            color: AppColors.homeMuted,
            fontSize: 13,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        _FormCard(
          children: [
            _RegisterInput(
              fieldKey: const Key('register-company-name'),
              label: '企业名称 *',
              controller: _companyName,
              hint: '请输入营业执照上的企业全称',
              maxLength: 100,
              textInputAction: TextInputAction.next,
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return '请输入企业名称';
                if (text.length > 100) return '企业名称不能超过100个字符';
                return null;
              },
            ),
            const SizedBox(height: 14),
            _RegisterInput(
              fieldKey: const Key('register-credit-code'),
              label: '统一社会信用代码',
              controller: _creditCode,
              hint: '选填，建议与营业执照一致',
              maxLength: 30,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 14),
            _RegisterInput(
              fieldKey: const Key('register-address'),
              label: '详细地址',
              controller: _address,
              hint: '选填，如：杭州市西湖区文三路 90 号',
              maxLength: 200,
              textInputAction: TextInputAction.next,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _FormCard(
          children: [
            _PickerRow(
              fieldKey: const Key('register-industry'),
              label: '所属行业',
              value: _industry.isEmpty ? '请选择' : _industry,
              onTap: _pickIndustry,
            ),
            const Divider(height: 1, thickness: .5, color: AppColors.hairline),
            _PickerRow(
              fieldKey: const Key('register-company-size'),
              label: '企业规模',
              value: _companySize.isEmpty ? '请选择' : _companySize,
              onTap: _pickCompanySize,
            ),
            const Divider(height: 1, thickness: .5, color: AppColors.hairline),
            _RegisterInput(
              fieldKey: const Key('register-city'),
              label: '所在城市',
              controller: _city,
              hint: '选填，如：杭州',
              maxLength: 50,
              textInputAction: TextInputAction.next,
            ),
          ],
        ),
        const SizedBox(height: 12),
        const _TipCard(
          icon: Icons.info_outline_rounded,
          text: '企业名称提交后将用于平台审核，请确认与营业执照完全一致。',
        ),
      ],
    ),
  );

  Widget _qualificationStep() => ListView(
    key: const Key('register-qualification-page'),
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
    children: [
      const Text(
        '上传资质材料',
        style: TextStyle(
          color: AppColors.loginInk,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        '营业执照为必传材料，将在最后提交时统一上传，仅用于平台资质审核。',
        style: TextStyle(color: AppColors.homeMuted, fontSize: 13, height: 1.6),
      ),
      const SizedBox(height: 16),
      _LicenseCard(
        hasImage: _license != null,
        imageBytes: _license?.bytes,
        onChoose: _chooseLicense,
        onPreview: _showLicensePreview,
      ),
      const SizedBox(height: 12),
      const _TipCard(
        icon: Icons.verified_user_outlined,
        text: '请上传营业执照原件照片，确保企业名称、统一社会信用代码清晰完整；图片仅用于企业认证审核，不会展示给求职者。',
      ),
    ],
  );

  Widget _accountStep() => Form(
    key: _accountForm,
    child: ListView(
      key: const Key('register-account-page'),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      children: [
        const Text(
          '经办人与账号',
          style: TextStyle(
            color: AppColors.loginInk,
            fontSize: 22,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '经办人负责接收审核通知，登录账号将作为企业管理员账号。',
          style: TextStyle(
            color: AppColors.homeMuted,
            fontSize: 13,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        _FormCard(
          children: [
            _RegisterInput(
              fieldKey: const Key('register-contact-name'),
              label: '经办人姓名 *',
              controller: _contactName,
              hint: '请输入真实姓名',
              maxLength: 50,
              textInputAction: TextInputAction.next,
              validator: _required('请输入经办人姓名'),
            ),
            const SizedBox(height: 14),
            _RegisterInput(
              fieldKey: const Key('register-phone'),
              label: '手机号 *',
              controller: _phone,
              hint: '用于接收审核通知',
              maxLength: 11,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return '请输入手机号';
                if (!RegExp(r'^1[3-9]\d{9}$').hasMatch(text)) {
                  return '请输入正确的手机号';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            _RegisterInput(
              fieldKey: const Key('register-email'),
              label: '邮箱',
              controller: _email,
              hint: '选填，用于接收审核结果',
              maxLength: 100,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              onChanged: _onRegisterEmailChanged,
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isNotEmpty &&
                    !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
                  return '请输入正确的邮箱';
                }
                return null;
              },
            ),
            if (_email.text.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              _RegisterInput(
                fieldKey: const Key('register-email-code'),
                label: '邮箱验证码 *',
                controller: _emailCode,
                hint: '6 位验证码',
                maxLength: 6,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                suffix: TextButton(
                  key: const Key('register-email-code-send'),
                  onPressed: _emailCodeSending || _emailResendRemaining > 0
                      ? null
                      : _sendRegisterEmailCode,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _emailCodeSending
                          ? '发送中…'
                          : _emailResendRemaining > 0
                          ? '${_emailResendRemaining}s 后重发'
                          : '获取验证码',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                validator: (value) {
                  if (_email.text.trim().isEmpty) return null;
                  final text = value?.trim() ?? '';
                  if (!RegExp(r'^\d{6}$').hasMatch(text)) {
                    return '请输入 6 位邮箱验证码';
                  }
                  return null;
                },
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _FormCard(
          children: [
            _RegisterInput(
              fieldKey: const Key('register-username'),
              label: '登录账号 *',
              controller: _username,
              hint: '2–20 个字符',
              maxLength: 20,
              textInputAction: TextInputAction.next,
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.length < 2 || text.length > 20) {
                  return '账号长度需在 2–20 个字符之间';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            _RegisterInput(
              fieldKey: const Key('register-password'),
              label: '登录密码 *',
              controller: _password,
              hint: '5–20 个字符',
              maxLength: 20,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              suffix: IconButton(
                tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: AppColors.homeMuted,
                ),
              ),
              validator: (value) {
                final text = value ?? '';
                if (text.length < 5 || text.length > 20) {
                  return '密码长度需在 5–20 个字符之间';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            _RegisterInput(
              fieldKey: const Key('register-confirm-password'),
              label: '确认密码 *',
              controller: _confirmPassword,
              hint: '请再次输入登录密码',
              maxLength: 20,
              obscureText: _obscureConfirm,
              textInputAction: TextInputAction.done,
              suffix: IconButton(
                tooltip: _obscureConfirm ? '显示密码' : '隐藏密码',
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: AppColors.homeMuted,
                ),
              ),
              validator: (value) {
                if (value != _password.text) return '两次输入的密码不一致';
                return null;
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        _CaptchaCard(
          enabled: _captchaEnabled,
          loading: _captchaLoading,
          error: _captchaError,
          bytes: _captchaBytes,
          controller: _captcha,
          onRefresh: _loadCaptcha,
        ),
        const SizedBox(height: 12),
        const _TipCard(
          icon: Icons.schedule_outlined,
          text: '提交后平台将在 1–3 个工作日内完成审核，审核通过后即可使用该账号登录。',
        ),
      ],
    ),
  );
}

String? Function(String?) _required(String message) =>
    (value) => (value?.trim() ?? '').isEmpty ? message : null;

class _RegisterBackdrop extends StatelessWidget {
  const _RegisterBackdrop();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.loginBackground,
          AppColors.primarySoft,
          AppColors.loginSky,
        ],
        stops: [0, .55, 1],
      ),
    ),
    child: Stack(
      children: [
        Positioned(
          right: -80,
          top: -90,
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.loginBlueLight.withValues(alpha: .10),
            ),
          ),
        ),
        Positioned(
          left: -100,
          bottom: 40,
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .40),
            ),
          ),
        ),
      ],
    ),
  );
}

class _RegisterTopBar extends StatelessWidget {
  const _RegisterTopBar({required this.step, required this.onBack});

  final int step;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 4, 18, 2),
    child: Row(
      children: [
        IconButton(
          key: const Key('register-back'),
          tooltip: '返回',
          onPressed: onBack,
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 19,
            color: AppColors.loginInk,
          ),
        ),
        const Expanded(
          child: Text(
            '企业入驻',
            style: TextStyle(
              color: AppColors.loginInk,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          '${step + 1} / 4',
          style: const TextStyle(
            color: AppColors.homeMuted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

class _StepProgress extends StatelessWidget {
  const _StepProgress({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
    child: Row(
      children: [
        for (var index = 0; index < 4; index++) ...[
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              height: 3,
              decoration: BoxDecoration(
                color: index <= step
                    ? AppColors.interactive
                    : AppColors.loginBorder.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          if (index != 3) const SizedBox(width: 5),
        ],
      ],
    ),
  );
}

class _AgreementCard extends StatelessWidget {
  const _AgreementCard({
    required this.icon,
    required this.title,
    required this.paragraphs,
  });

  final IconData icon;
  final String title;
  final List<String> paragraphs;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .92),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .9)),
      boxShadow: [
        BoxShadow(
          color: AppColors.loginBlue.withValues(alpha: .05),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.interactive, size: 20),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.loginInk,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final paragraph in paragraphs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              paragraph,
              style: const TextStyle(
                color: AppColors.bodySoft,
                fontSize: 13,
                height: 1.68,
              ),
            ),
          ),
      ],
    ),
  );
}

class _FormCard extends StatelessWidget {
  const _FormCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .9)),
      boxShadow: [
        BoxShadow(
          color: AppColors.loginBlue.withValues(alpha: .05),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(children: children),
  );
}

class _RegisterInput extends StatelessWidget {
  const _RegisterInput({
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.hint,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.obscureText = false,
    this.suffix,
    this.validator,
    this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final TextEditingController controller;
  final String hint;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final Widget? suffix;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          color: AppColors.bodySoft,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 7),
      TextFormField(
        key: fieldKey,
        controller: controller,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        obscureText: obscureText,
        validator: validator,
        onChanged: onChanged,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        style: const TextStyle(color: AppColors.body, fontSize: 15),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: AppColors.homeSubtle, fontSize: 14),
          counterText: '',
          suffixIcon: suffix,
          filled: true,
          fillColor: AppColors.fieldBackground,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 13,
            vertical: 13,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: AppColors.hairline),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: AppColors.interactive),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: AppColors.red),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: AppColors.red),
          ),
        ),
      ),
    ],
  );
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final Key fieldKey;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: fieldKey,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.bodySoft,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: value == '请选择' ? AppColors.homeSubtle : AppColors.body,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            size: 19,
            color: AppColors.homeSubtle,
          ),
        ],
      ),
    ),
  );
}

class _TipCard extends StatelessWidget {
  const _TipCard({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.primarySoft.withValues(alpha: .72),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.interactive),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.bodySoft,
              fontSize: 12,
              height: 1.55,
            ),
          ),
        ),
      ],
    ),
  );
}

class _LicenseCard extends StatelessWidget {
  const _LicenseCard({
    required this.hasImage,
    required this.imageBytes,
    required this.onChoose,
    required this.onPreview,
  });

  final bool hasImage;
  final Uint8List? imageBytes;
  final VoidCallback onChoose;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .9)),
      boxShadow: [
        BoxShadow(
          color: AppColors.loginBlue.withValues(alpha: .05),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: hasImage
        ? Column(
            children: [
              GestureDetector(
                key: const Key('register-license-preview'),
                onTap: onPreview,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    height: 220,
                    color: AppColors.fieldBackground,
                    child: imageBytes != null
                        ? Image.memory(imageBytes!, fit: BoxFit.contain)
                        : const Center(
                            child: Text(
                              '图片加载失败，请重新选择',
                              style: TextStyle(
                                color: AppColors.homeMuted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                key: const Key('register-license-change'),
                onPressed: onChoose,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('重新选择营业执照'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.interactive,
                ),
              ),
            ],
          )
        : Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.badge_outlined,
                  color: AppColors.interactive,
                  size: 32,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '上传营业执照',
                style: TextStyle(
                  color: AppColors.loginInk,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                '支持 JPG、PNG、GIF、BMP，不超过 5MB',
                style: TextStyle(color: AppColors.homeMuted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton.icon(
                  key: const Key('register-license-upload'),
                  onPressed: onChoose,
                  icon: const Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 19,
                  ),
                  label: const Text('拍照或从相册选择'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.interactive,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
  );
}

class _CaptchaCard extends StatelessWidget {
  const _CaptchaCard({
    required this.enabled,
    required this.loading,
    required this.error,
    required this.bytes,
    required this.controller,
    required this.onRefresh,
  });

  final bool enabled;
  final bool loading;
  final String? error;
  final Uint8List? bytes;
  final TextEditingController controller;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Container(
        height: 54,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (error != null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                error!,
                style: const TextStyle(color: AppColors.red, fontSize: 12),
              ),
            ),
            TextButton(
              key: const Key('register-captcha-retry'),
              onPressed: onRefresh,
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (!enabled) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .94),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextFormField(
              key: const Key('register-captcha'),
              controller: controller,
              maxLength: 8,
              textInputAction: TextInputAction.done,
              validator: (value) =>
                  (value?.trim() ?? '').isEmpty ? '请输入图形验证码' : null,
              style: const TextStyle(color: AppColors.body, fontSize: 15),
              decoration: InputDecoration(
                hintText: '图形验证码',
                hintStyle: const TextStyle(
                  color: AppColors.homeSubtle,
                  fontSize: 14,
                ),
                counterText: '',
                filled: true,
                fillColor: AppColors.fieldBackground,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.hairline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.interactive),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            key: const Key('register-captcha-image'),
            onTap: onRefresh,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 105,
                height: 40,
                color: AppColors.fieldBackground,
                child: bytes == null
                    ? const Icon(
                        Icons.refresh_rounded,
                        color: AppColors.interactive,
                        size: 20,
                      )
                    : Image.memory(bytes!, fit: BoxFit.cover),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceSheet extends StatelessWidget {
  const _SourceSheet({required this.onCamera, required this.onGallery});

  final VoidCallback onCamera;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.only(bottom: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _sheetAction(
                key: const Key('register-license-camera'),
                label: '拍照',
                onTap: onCamera,
              ),
              const Divider(
                height: .5,
                thickness: .5,
                color: AppColors.hairline,
              ),
              _sheetAction(
                key: const Key('register-license-gallery'),
                label: '从手机相册选择',
                onTap: onGallery,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          child: _sheetAction(
            key: const Key('register-license-cancel'),
            label: '取消',
            onTap: () => Navigator.pop(context),
          ),
        ),
      ],
    ),
  );

  Widget _sheetAction({
    required Key key,
    required String label,
    required VoidCallback onTap,
  }) => InkWell(
    key: key,
    onTap: onTap,
    child: SizedBox(
      height: 56,
      width: double.infinity,
      child: Center(
        child: Text(
          label,
          style: const TextStyle(
            color: Color(0xff191919),
            fontSize: 17,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    ),
  );
}
