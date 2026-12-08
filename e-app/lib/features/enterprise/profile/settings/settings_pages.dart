import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../data/profile_data_source.dart';
import '../models/profile_view_data.dart';

/// 设置子页统一外框：白底、居中标题、微信式返回箭头。
class _SettingsFrame extends StatelessWidget {
  const _SettingsFrame({
    required this.title,
    required this.child,
    this.backKey,
    this.action,
    this.backgroundColor,
  });
  final String title;
  final Widget child;
  final Key? backKey;
  final Widget? action;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final background = backgroundColor ?? AppColors.canvas;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: background,
        title: Text(
          title,
          style: const TextStyle(
            color: AppColors.ink,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        leading: IconButton(
          key: backKey,
          tooltip: '返回',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 21),
        ),
        actions: [?action, const SizedBox(width: 8)],
      ),
      body: child,
    );
  }
}

/// 账号与安全：仅保留修改密码、登录设备、微信绑定与登录验证。
class AccountSecurityPage extends StatelessWidget {
  const AccountSecurityPage({super.key, required this.source});
  final ProfileDataSource source;

  Future<void> _password(BuildContext context) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ChangePasswordPage(onSave: source.changePassword),
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(milliseconds: 1500),
          content: Text('密码已修改，当前会话可继续使用'),
        ),
      );
    }
  }

  void _placeholder(BuildContext context, String title, String message) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlaceholderSettingsPage(title: title, message: message),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: '账号与安全',
    backKey: const Key('profile-security-back'),
    child: ListView(
      key: const Key('profile-security-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _SecurityRow(
          key: const Key('profile-change-password'),
          icon: Icons.key_outlined,
          title: '修改密码',
          detail: '修改登录密码',
          onTap: () => _password(context),
        ),
        _SecurityRow(
          key: const Key('profile-security-devices'),
          icon: Icons.devices_outlined,
          title: '登录过的设备',
          detail: '功能开发中',
          onTap: () => _placeholder(context, '登录过的设备', '登录设备管理功能开发中'),
        ),
        _SecurityRow(
          key: const Key('profile-security-wechat'),
          icon: Icons.chat_outlined,
          title: '绑定微信',
          detail: '功能开发中',
          onTap: () => _placeholder(context, '绑定微信', '微信绑定功能开发中'),
        ),
        _SecurityRow(
          key: const Key('profile-security-login-verify'),
          icon: Icons.verified_user_outlined,
          title: '登录验证',
          detail: '功能开发中',
          onTap: () => _placeholder(context, '登录验证', '登录验证功能开发中'),
        ),
      ],
    ),
  );
}

class _SecurityRow extends StatelessWidget {
  const _SecurityRow({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    this.onTap,
  });
  final IconData icon;
  final String title, detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Icon(icon, color: AppColors.interactive, size: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 16, color: AppColors.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 22, color: AppColors.muted),
        ],
      ),
    ),
  );
}

/// 修改登录密码：独立页面，不再使用弹窗。
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key, required this.onSave});
  final Future<void> Function(String, String) onSave;
  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _form = GlobalKey<FormState>();
  final _old = TextEditingController(),
      _new = TextEditingController(),
      _confirm = TextEditingController();
  final _visible = <String, bool>{};
  bool _saving = false;
  String? _error;
  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_old.text, _new.text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = profileError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    String id,
    String label,
    TextEditingController controller,
    String? Function(String?) validator,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: Key('profile-password-$id'),
      controller: controller,
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      enabled: !_saving,
      obscureText: !(_visible[id] ?? false),
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: AppColors.fieldBackground,
        suffixIcon: IconButton(
          tooltip: (_visible[id] ?? false) ? '隐藏密码' : '显示密码',
          onPressed: _saving
              ? null
              : () => setState(() => _visible[id] = !(_visible[id] ?? false)),
          icon: Icon(
            (_visible[id] ?? false)
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
        ),
      ),
      validator: validator,
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: _SettingsFrame(
      title: '修改密码',
      backKey: const Key('profile-password-back'),
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            const Text(
              '修改登录密码',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '新密码长度为 6 至 20 个字符，修改后当前会话可继续使用。',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            _field(
              'old',
              '旧密码',
              _old,
              (value) => value == null || value.isEmpty ? '请输入旧密码' : null,
            ),
            _field('new', '新密码', _new, (value) {
              if (value == null || value.length < 6 || value.length > 20) {
                return '新密码长度为6至20个字符';
              }
              if (value == _old.text) return '新密码不能与旧密码相同';
              return null;
            }),
            _field(
              'confirm',
              '确认新密码',
              _confirm,
              (value) => value != _new.text || value == null || value.isEmpty
                  ? '两次新密码不一致'
                  : null,
            ),
            if (_error != null) ...[
              Text(
                _error!,
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('profile-password-save'),
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: Text(_saving ? '保存中…' : '确认修改'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// 通知与提醒 / 通用设置：独立页面承载原有偏好项。
class PreferencesSettingsPage extends StatefulWidget {
  const PreferencesSettingsPage({
    super.key,
    required this.profile,
    required this.source,
    required this.notifications,
    this.title,
  });
  final EnterpriseProfile profile;
  final ProfileDataSource source;
  final bool notifications;
  final String? title;
  @override
  State<PreferencesSettingsPage> createState() =>
      _PreferencesSettingsPageState();
}

class _PreferencesSettingsPageState extends State<PreferencesSettingsPage> {
  ProfilePreferences? _value;
  String? _error;
  bool _loading = true, _saving = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final value = await widget.source.loadPreferences(widget.profile.id);
      if (mounted) {
        setState(() {
          _value = value;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '本机设置读取失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(ProfilePreferences value) =>
      widget.source.savePreferences(widget.profile.id, value);

  Future<void> _toggle(String key, bool value) async {
    final current = _value;
    if (current == null || _saving) return;
    await _update(current.copyWith(notices: {...current.notices, key: value}));
  }

  /// 通用设置：改动即写入，失败回滚并提示。
  Future<void> _update(ProfilePreferences next) async {
    final current = _value;
    if (current == null || _saving) return;
    setState(() {
      _value = next;
      _saving = true;
    });
    try {
      await _save(next);
    } catch (error) {
      if (mounted) {
        setState(() => _value = current);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            duration: Duration(milliseconds: 1500),
            content: Text('保存失败，请重试'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editDuration() async {
    final current = _value;
    if (current == null || _saving) return;
    final minutes = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => _DurationInputPage(initial: current.duration),
      ),
    );
    if (minutes != null && mounted) {
      await _update(current.copyWith(duration: minutes));
    }
  }

  Future<void> _chooseCalendar() async {
    final current = _value;
    if (current == null || _saving) return;
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _PreferenceChoicePage(
          title: '日历同步偏好',
          value: current.calendar,
          options: ProfilePreferences.calendarOptions,
        ),
      ),
    );
    if (value != null && mounted) {
      await _update(current.copyWith(calendar: value));
    }
  }

  Future<void> _chooseFrequency() async {
    final current = _value;
    if (current == null || _saving) return;
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _PreferenceChoicePage(
          title: '通知频率偏好',
          value: current.frequency,
          options: ProfilePreferences.frequencyOptions,
        ),
      ),
    );
    if (value != null && mounted) {
      await _update(current.copyWith(frequency: value));
    }
  }

  Iterable<Widget> _notificationRows(ProfilePreferences value) sync* {
    for (final entry in const {
      'interview': ('面试提醒', '面试开始前的提醒', Icons.schedule_outlined),
      'resume': ('简历入库', '新候选人投递时的提醒', Icons.description_outlined),
      'message': ('候选人消息', '候选人发来消息时的提醒', Icons.chat_bubble_outline),
      'system': ('系统更新', '产品更新与维护公告', Icons.campaign_outlined),
    }.entries) {
      yield SwitchListTile.adaptive(
        key: Key('profile-notice-${entry.key}'),
        contentPadding: EdgeInsets.zero,
        secondary: Icon(entry.value.$3, color: AppColors.interactive, size: 22),
        title: Text(entry.value.$1, style: const TextStyle(fontSize: 15)),
        subtitle: Text(
          entry.value.$2,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
        value: value.notices[entry.key]!,
        onChanged: _saving ? null : (next) => _toggle(entry.key, next),
      );
    }
  }

  List<Widget> _generalRows(ProfilePreferences value) => [
    _PreferenceRow(
      key: const Key('profile-pref-duration'),
      label: '偏好面试时长',
      value: '${value.duration} 分钟',
      onTap: _saving ? null : _editDuration,
    ),
    const Divider(height: 1, indent: 20, color: AppColors.hairline),
    _PreferenceRow(
      key: const Key('profile-pref-calendar'),
      label: '日历同步偏好',
      value:
          ProfilePreferences.calendarOptions[value.calendar] ?? value.calendar,
      onTap: _saving ? null : _chooseCalendar,
    ),
    const Divider(height: 1, indent: 20, color: AppColors.hairline),
    _PreferenceRow(
      key: const Key('profile-pref-frequency'),
      label: '通知频率偏好',
      value:
          ProfilePreferences.frequencyOptions[value.frequency] ??
          value.frequency,
      onTap: _saving ? null : _chooseFrequency,
    ),
    const Divider(height: 1, indent: 20, color: AppColors.hairline),
    const _PreferenceRow(label: '语言', value: '简体中文'),
    const Divider(height: 1, indent: 20, color: AppColors.hairline),
    const _PreferenceRow(label: '时区', value: 'UTC+08:00 · 北京 / 上海'),
  ];

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: widget.title ?? (widget.notifications ? '通知与提醒' : '通用设置'),
    backKey: Key(
      widget.notifications ? 'profile-notice-back' : 'profile-general-back',
    ),
    child: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: EdgeInsets.zero,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('重新读取设置'),
                      ),
                    ],
                  ),
                )
              else if (_value != null)
                if (widget.notifications)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Column(children: [..._notificationRows(_value!)]),
                  )
                else
                  ..._generalRows(_value!),
            ],
          ),
  );
}

class _PreferenceRow extends StatelessWidget {
  const _PreferenceRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
  });
  final String label, value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 16, color: AppColors.ink),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: const TextStyle(fontSize: 15, color: AppColors.textMuted),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 22, color: AppColors.muted),
          ],
        ],
      ),
    ),
  );
}

class _PreferenceChoicePage extends StatelessWidget {
  const _PreferenceChoicePage({
    required this.title,
    required this.value,
    required this.options,
  });
  final String title, value;
  final Map<String, String> options;

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: title,
    child: ListView(
      children: [
        for (final entry in options.entries)
          InkWell(
            key: Key('profile-pref-option-${entry.key}'),
            onTap: () => Navigator.pop(context, entry.key),
            child: SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.value,
                        style: const TextStyle(
                          fontSize: 16,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    if (entry.key == value)
                      const Icon(Icons.check, size: 22, color: AppColors.green),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _DurationInputPage extends StatefulWidget {
  const _DurationInputPage({required this.initial});
  final int initial;
  @override
  State<_DurationInputPage> createState() => _DurationInputPageState();
}

class _DurationInputPageState extends State<_DurationInputPage> {
  late final _controller = TextEditingController(text: '${widget.initial}');

  bool get _valid {
    final minutes = int.tryParse(_controller.text.trim());
    return minutes != null && minutes >= 5 && minutes <= 240;
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  void _onChanged() => setState(() {});

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() {
    final minutes = int.tryParse(_controller.text.trim());
    if (minutes == null || minutes < 5 || minutes > 240) return;
    Navigator.pop(context, minutes);
  }

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: '偏好面试时长',
    backKey: const Key('profile-duration-back'),
    backgroundColor: AppColors.background,
    action: TextButton(
      key: const Key('profile-duration-done'),
      onPressed: _valid ? _done : null,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.interactive,
        disabledForegroundColor: AppColors.muted,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
      child: const Text('完成'),
    ),
    child: ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          color: AppColors.canvas,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            key: const Key('profile-duration-input'),
            controller: _controller,
            keyboardType: TextInputType.number,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            style: const TextStyle(fontSize: 16, color: AppColors.ink),
            decoration: const InputDecoration(
              hintText: '5–240',
              hintStyle: TextStyle(color: AppColors.muted),
              suffixText: '分钟',
              suffixStyle: TextStyle(color: AppColors.muted),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 18),
            ),
          ),
        ),
      ],
    ),
  );
}

/// 关于：由弹窗改为独立页面。
class AboutSettingsPage extends StatelessWidget {
  const AboutSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: '关于智能面试官',
    backKey: const Key('profile-about-back'),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: const [
        Icon(Icons.work_outline, size: 56, color: AppColors.interactive),
        SizedBox(height: 12),
        Text(
          '智能面试官 · 企业端',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.ink,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: 8),
        Text(
          '管理招聘岗位、沟通求职者与安排面试。\nAI 分析结果仅供招聘人员参考。',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
        ),
      ],
    ),
  );
}

/// 未接入能力的占位页，保持“打开新页面”的交互一致。
class PlaceholderSettingsPage extends StatelessWidget {
  const PlaceholderSettingsPage({
    super.key,
    required this.title,
    required this.message,
  });
  final String title, message;

  @override
  Widget build(BuildContext context) => _SettingsFrame(
    title: title,
    backKey: Key('profile-placeholder-${title.hashCode}'),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.construction_outlined,
              size: 48,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
          ],
        ),
      ),
    ),
  );
}
