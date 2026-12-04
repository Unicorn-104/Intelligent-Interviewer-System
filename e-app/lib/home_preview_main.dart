import 'package:flutter/material.dart';

import 'features/enterprise/dashboard/home_data_source.dart';
import 'features/enterprise/dashboard/home_models.dart';
import 'features/enterprise/dashboard/models/home_activity.dart';
import 'features/enterprise/dashboard/home_page.dart';
import 'features/enterprise/enterprise_shell.dart';
import 'theme/app_theme.dart';

/// Offline visual preview only. Production main.dart always uses real APIs.
void main() => runApp(const HomeDesignPreview());

class HomeDesignPreview extends StatelessWidget {
  const HomeDesignPreview({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '企业端首页 · 设计预览',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: EnterpriseModuleShell(
      onLogout: () {},
      pollMessageUnread: false,
      loadMessageUnread: () async => 3,
      tabBuilders: [
        (context) => HomePage(
          dataSource: PreviewHomeDataSource(),
          onNotifications: () => _notice(context),
          onFeatures: () => _notice(context),
          onInterviews: () => _notice(context),
          onJobs: () => _notice(context),
          onOpenApplication: (_) async => _notice(context),
        ),
        (_) => const _PreviewNotice('岗位'),
        (_) => const _PreviewNotice('消息'),
        (_) => const _PreviewNotice('我的'),
      ],
    ),
  );

  static void _notice(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('设计预览'),
      content: const Text('此入口使用示例数据。完整业务操作请运行 lib/main.dart 并登录。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('知道了'),
        ),
      ],
    ),
  );
}

class _PreviewNotice extends StatelessWidget {
  const _PreviewNotice(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: const Center(
      child: Text('设计预览 · 示例数据\n完整业务请从正式入口登录', textAlign: TextAlign.center),
    ),
  );
}

class PreviewHomeDataSource extends HomeDataSource {
  @override
  Future<HomeTodayOverview> loadToday() async => HomeTodayOverview(
    date: now,
    asOf: now,
    metrics: const {
      HomeActivityKind.application: HomeTodayMetric(12, 12),
      HomeActivityKind.interview: HomeTodayMetric(3, 3),
      HomeActivityKind.position: HomeTodayMetric(1, 1),
    },
    briefs: [
      for (final (kind, count, title, minutes) in [
        (HomeActivityKind.application, 12, '储能 BMS 嵌入式软件工程师', 2),
        (HomeActivityKind.interview, 3, '医疗器械法规注册专员', 18),
        (HomeActivityKind.position, 1, 'AI 应用开发工程师', 40),
      ])
        HomeActivityBrief(
          count: count,
          latest: HomeActivity(
            id: kind.value,
            kind: kind,
            positionId: 1,
            positionTitle: title,
            occurredAt: now.subtract(Duration(minutes: minutes)),
          ),
        ),
    ],
  );

  @override
  Future<HomeActivityPageData> loadActivities({String? cursor}) async =>
      HomeActivityPageData(
        (await loadToday()).briefs.map((brief) => brief.latest).toList(),
      );
  @override
  DateTime get now => DateTime.utc(2026, 12, 1, 6);
  @override
  Future<HomeIdentity> loadIdentity() async =>
      const HomeIdentity(company: '杭州云智科技有限公司', nickname: '乔瑟夫');
  @override
  Future<int> loadUnread() async => 0;
  @override
  Future<HomeStats> loadStats() async => const HomeStats(
    activePositions: 6,
    pendingInterviews: 0,
    weeklyCompleted: 0,
  );
  @override
  Future<List<HomeInterview>> loadInterviewsOn(DateTime day) async => [];
  @override
  Future<HomePageSlice<HomeInterview>> loadInterviews({
    int page = 1,
    int minimum = 3,
    DateTime? from,
  }) async => const HomePageSlice([]);
  @override
  Future<HomePageSlice<HomeApplication>> loadApplications({
    int page = 1,
  }) async => HomePageSlice([
    for (final item in [
      ('储能 BMS 嵌入式软件工程师', '储能研发部', 22000, 32000, '3-5年', 0),
      ('医疗器械法规注册专员', '法规与质量部', 15000, 23000, '2-4年', 2),
      ('产品经理', '产品部', 9000, 15000, '应届/1年', 0),
    ])
      HomeApplication({
        'posId': item.$3,
        'title': item.$1,
        'dept': item.$2,
        'salaryMin': item.$3,
        'salaryMax': item.$4,
        'experience': item.$5,
        'applicantCount': item.$6,
        'education': 3,
      }),
  ]);
}
