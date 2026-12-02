import 'package:flutter/material.dart';

import '../core/network/api_client.dart';
import '../features/auth/domain/auth_session.dart';
import '../features/applications/presentation/application_screen.dart';
import '../features/interviews/presentation/interview_screen.dart';
import '../features/profile/data/profile_api.dart';
import '../features/profile/domain/user_profile.dart';
import '../features/profile/presentation/profile_controller.dart';
import '../widgets/profile_summary_card.dart';
import '../theme/app_theme.dart';
import 'profile_edit_screen.dart';
import 'favorites_screen.dart';
import 'resume_screen.dart';
import 'settings_screen.dart';
import 'support_screens.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.session,
    required this.onLogout,
    this.refreshVersion = 0,
  });

  final AuthSession session;
  final Future<void> Function() onLogout;
  final int refreshVersion;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ApiClient _client;
  late final ProfileController _controller;

  @override
  void initState() {
    super.initState();
    _client = ApiClient();
    _controller = ProfileController(
      ProfileApi(_client),
      session: widget.session,
    );
    _controller.load();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FF),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F7FF),
        surfaceTintColor: Colors.transparent,
        titleSpacing: 20,
        title: const Text(
          '我的',
          style: TextStyle(
            color: Color(0xFF101D3C),
            fontSize: 23,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '设置',
            onPressed: _openSettings,
            icon: const Icon(
              Icons.settings_outlined,
              color: Color(0xFF18365F),
              size: 26,
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final profile = _controller.profile;
          return RefreshIndicator(
            onRefresh: _controller.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                if (_controller.loading)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                ProfileSummaryCard(
                  profile: profile,
                  onEdit: () => _openEditor(profile),
                ),
                if (_controller.errorMessage case final message?) ...[
                  const SizedBox(height: 12),
                  _LoadError(message: message, onRetry: _controller.load),
                ],
                const SizedBox(height: 12),
                _StatsCard(profile: profile, onSelected: _openCareer),
                const SizedBox(height: 16),
                const _SectionTitle(title: '我的'),
                const SizedBox(height: 10),
                _CareerOverview(profile: profile),
                const SizedBox(height: 16),
                const _SectionTitle(title: '求职管理'),
                const SizedBox(height: 10),
                _MenuGroup(
                  items: const [
                    _MenuItem(Icons.description_outlined, '简历管理', ''),
                    _MenuItem(Icons.send_outlined, '我的投递', ''),
                    _MenuItem(Icons.calendar_month_outlined, '面试日程', ''),
                    _MenuItem(Icons.bookmark_outline, '我的收藏', ''),
                  ],
                  onTap: _openCareer,
                ),
                const SizedBox(height: 16),
                const _SectionTitle(title: '帮助与服务'),
                const SizedBox(height: 10),
                _MenuGroup(
                  items: const [
                    _MenuItem(Icons.help_outline, '帮助中心', ''),
                    _MenuItem(Icons.feedback_outlined, '问题反馈', ''),
                    _MenuItem(Icons.support_agent_outlined, '联系客服', ''),
                  ],
                  onTap: _openSupport,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openEditor(UserProfile profile) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            ProfileEditScreen(initialProfile: profile, controller: _controller),
      ),
    );
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('个人资料已保存')));
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          session: widget.session,
          onLogout: widget.onLogout,
          profile: _controller.profile,
        ),
      ),
    );
  }

  Future<void> _openSupport(String title) async {
    final screen = switch (title) {
      '帮助中心' => HelpCenterScreen(session: widget.session),
      '问题反馈' => FeedbackScreen(session: widget.session),
      '联系客服' => ContactSupportScreen(session: widget.session),
      _ => null,
    };
    if (screen == null) return;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => screen));
  }

  void _showComingSoon(String title) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$title功能将在对应业务模块中接入')));
  }

  Future<void> _openCareer(String title) async {
    final screen = switch (title) {
      '简历管理' => ResumeScreen(session: widget.session, showAppBar: true),
      '我的投递' => ApplicationScreen(session: widget.session),
      '面试日程' => InterviewScreen(session: widget.session),
      '我的收藏' => FavoritesScreen(session: widget.session),
      _ => null,
    };
    if (screen == null) {
      _showComingSoon(title);
      return;
    }
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _controller.load();
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06739EE8),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(color: Colors.transparent, child: child),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.profile, required this.onSelected});

  final UserProfile profile;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return _ProfileCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            _Stat(
              value: '${profile.applicationCount}',
              label: '我的投递',
              onTap: () => onSelected('我的投递'),
            ),
            const _VerticalDivider(),
            _Stat(
              value: '${profile.interviewCount}',
              label: '面试安排',
              onTap: () => onSelected('面试日程'),
            ),
            const _VerticalDivider(),
            _Stat(
              value: '${profile.favoriteCount}',
              label: '收藏',
              onTap: () => onSelected('我的收藏'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.onTap});

  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: Color(0xFF0767F5),
                  fontSize: 22,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF101D3C),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  const _VerticalDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 34, color: const Color(0xFFDFE7F5));
  }
}

class _CareerOverview extends StatelessWidget {
  const _CareerOverview({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    return _ProfileCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _OverviewItem(
                    icon: Icons.business_center_outlined,
                    label: '期望职位',
                    value: profile.targetDirection ?? '待完善',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _OverviewItem(
                    icon: Icons.badge_outlined,
                    label: '当前状态',
                    value: profile.statusLabel,
                  ),
                ),
              ],
            ),
            const Divider(height: 20, thickness: 0.8, color: Color(0xFFCBD7EB)),
            Row(
              children: [
                Expanded(
                  child: _OverviewItem(
                    icon: Icons.location_on_outlined,
                    label: '期望城市',
                    value: profile.targetCity ?? profile.currentCity ?? '待完善',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _OverviewItem(
                    icon: Icons.bar_chart_rounded,
                    label: '工作年限',
                    value: profile.workYears > 0
                        ? '${profile.workYears} 年'
                        : '待完善',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewItem extends StatelessWidget {
  const _OverviewItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF1FF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 21, color: const Color(0xFF2267C6)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF8592AA),
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF101D3C),
                  fontSize: 13,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 15,
          decoration: BoxDecoration(
            color: const Color(0xFF2479FF),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF101D3C),
            fontSize: 18,
            height: 1.3,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _MenuItem {
  const _MenuItem(this.icon, this.title, this.subtitle);

  final IconData icon;
  final String title;
  final String subtitle;
}

class _MenuGroup extends StatelessWidget {
  const _MenuGroup({required this.items, required this.onTap});

  final List<_MenuItem> items;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return _ProfileCard(
      child: Column(
        children: [
          for (var index = 0; index < items.length; index++) ...[
            ListTile(
              minTileHeight: 46,
              minLeadingWidth: 26,
              contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              leading: Icon(
                items[index].icon,
                color: const Color(0xFF234674),
                size: 22,
              ),
              title: Text(
                items[index].title,
                style: const TextStyle(
                  color: Color(0xFF101D3C),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: items[index].subtitle.isEmpty
                  ? null
                  : Text(items[index].subtitle, maxLines: 1),
              trailing: const Icon(
                Icons.chevron_right,
                size: 20,
                color: Color(0xFF18365F),
              ),
              onTap: () => onTap(items[index].title),
            ),
            if (index != items.length - 1)
              const Divider(
                height: 1,
                thickness: 0.7,
                indent: 64,
                endIndent: 18,
                color: Color(0xFFDCE4F2),
              ),
          ],
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6F7),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18, color: AppColors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
