import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import 'data/profile_data_source.dart';
import 'models/profile_view_data.dart';
import 'settings/settings_pages.dart';

/// 设置首页：微信式纵向菜单，每一项进入独立页面，不再用页签或弹窗。
class AccountSettingsPage extends StatefulWidget {
  const AccountSettingsPage({
    super.key,
    required this.onLogout,
    required this.profile,
    this.source = const ProfileDataSource(),
  });
  final VoidCallback onLogout;
  final EnterpriseProfile profile;
  final ProfileDataSource source;
  @override
  State<AccountSettingsPage> createState() => AccountSettingsPageState();
}

class AccountSettingsPageState extends State<AccountSettingsPage> {
  bool _actionOpen = false;
  late String _accountEmail;

  @override
  void initState() {
    super.initState();
    _accountEmail = widget.profile.email;
  }

  Future<void> _open(Widget page) async {
    if (_actionOpen) return;
    setState(() => _actionOpen = true);
    try {
      await Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => page));
    } finally {
      if (mounted) setState(() => _actionOpen = false);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录？'),
        content: const Text('退出后可重新登录当前账号。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('profile-logout-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('退出登录'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.pop(context);
        widget.onLogout();
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_actionOpen,
    child: Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: AppColors.canvas,
        title: const Text(
          '设置',
          style: TextStyle(
            color: AppColors.ink,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        leading: IconButton(
          key: const Key('profile-settings-back'),
          tooltip: '返回',
          onPressed: _actionOpen ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 21),
        ),
      ),
      body: _settingsMenu(),
    ),
  );

  Widget _settingsMenu() => ListView(
    key: const Key('profile-settings-scroll'),
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
    children: [
      _menuRow(
        '账号与安全中心',
        key: const Key('profile-tab-0'),
        onTap: () => _open(
          AccountSecurityPage(
            source: widget.source,
            initialEmail: _accountEmail,
            onEmailChanged: (email) {
              if (mounted) setState(() => _accountEmail = email);
            },
          ),
        ),
      ),
      const SizedBox(height: 12),
      _menuRow(
        '通知与提醒',
        key: const Key('profile-tab-2'),
        onTap: () => _open(
          PreferencesSettingsPage(
            profile: widget.profile,
            source: widget.source,
            notifications: true,
          ),
        ),
      ),
      _menuRow(
        '隐私保护',
        onTap: () => _open(
          const PlaceholderSettingsPage(title: '隐私保护', message: '隐私保护功能开发中'),
        ),
      ),
      _menuRow(
        '通用设置',
        key: const Key('profile-tab-1'),
        onTap: () => _open(
          PreferencesSettingsPage(
            profile: widget.profile,
            source: widget.source,
            notifications: false,
          ),
        ),
      ),
      _menuRow(
        '消息设置',
        onTap: () => _open(
          PreferencesSettingsPage(
            profile: widget.profile,
            source: widget.source,
            notifications: true,
            title: '消息设置',
          ),
        ),
      ),
      _menuRow('关于智能面试官', onTap: () => _open(const AboutSettingsPage())),
      const Divider(height: 32, color: AppColors.hairline),
      _menuRow('当前身份', detail: '企业招聘者'),
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: TextButton(
          key: const Key('profile-logout'),
          onPressed: _actionOpen ? null : _logout,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 50),
            foregroundColor: AppColors.bodySoft,
            backgroundColor: AppColors.background,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          child: const Text('退出登录', style: TextStyle(fontSize: 16)),
        ),
      ),
    ],
  );

  Widget _menuRow(
    String label, {
    Key? key,
    String? detail,
    VoidCallback? onTap,
  }) => ListTile(
    key: key,
    contentPadding: EdgeInsets.zero,
    minVerticalPadding: 20,
    title: Text(
      label,
      style: const TextStyle(fontSize: 16, color: AppColors.ink),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (detail != null)
          Text(
            detail,
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        if (onTap != null)
          const Icon(Icons.chevron_right, size: 22, color: AppColors.muted),
      ],
    ),
    onTap: _actionOpen ? null : onTap,
  );
}
