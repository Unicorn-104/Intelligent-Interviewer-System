import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelligent_interviewer/core/network/api_client.dart';
import 'package:intelligent_interviewer/features/jobs/data/job_api.dart';
import 'package:intelligent_interviewer/features/resume/domain/app_resume.dart';
import 'package:intelligent_interviewer/models/job.dart';
import 'package:intelligent_interviewer/screens/recommend_screen.dart';
import 'package:intelligent_interviewer/screens/job_detail_screen.dart';
import 'package:intelligent_interviewer/theme/app_theme.dart';
import 'package:intelligent_interviewer/widgets/home_job_card.dart';
import 'company_test_support.dart' show session;
import 'job_favorites_test_support.dart';

class _Recommendations extends JobApi {
  _Recommendations(super.client);
  final resumeIds = <int>[];
  @override
  Future<List<Job>> recommendJobs(
    String token, {
    required int resumeId,
    String? keyword,
    String? filter,
    int? limit,
  }) async {
    resumeIds.add(resumeId);
    return [
      Job.fromJson({
        'positionId': 91,
        'title': '高级Java开发工程师',
        'company': '合成企业',
        'city': '杭州',
        'salaryMin': 22000,
        'salaryMax': 38000,
        'education': 3,
        'experience': '5-10年',
        'tags': ['Java', 'MySQL'],
        'matchScore': 70,
        'reason': '技能与岗位匹配',
      }),
    ];
  }
}

void main() {
  testWidgets('AI推荐复用紧凑卡片，保留简历、理由、收藏和详情投递入口', (tester) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = ApiClient();
    addTearDown(client.close);
    final recommendations = _Recommendations(client);
    final favorites = FakeJobFavoriteApi();
    addTearDown(favorites.client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: RecommendJobsScreen(
          session: session,
          resume: AppResume(
            resumeId: 17,
            resumeName: '个人简历',
            jobDirection: '软件工程师',
          ),
          jobApi: recommendations,
          favoriteApi: favorites,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(recommendations.resumeIds, [17]);
    expect(find.byType(HomeJobCard), findsOneWidget);
    expect(find.text('投递'), findsNothing);
    expect(find.text('22–38K'), findsOneWidget);
    expect(find.text('AI 匹配 70% · 仅供参考'), findsOneWidget);
    expect(find.text('推荐理由：技能与岗位匹配'), findsOneWidget);
    await tester.tap(find.byTooltip('收藏职位'));
    await tester.pumpAndSettle();
    expect(favorites.saves, [(91, true)]);
    await tester.tap(find.text('高级Java开发工程师'));
    await tester.pumpAndSettle();
    expect(find.byType(JobDetailScreen), findsOneWidget);
    expect(
      tester.widget<JobDetailScreen>(find.byType(JobDetailScreen)).onApply,
      isNotNull,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消收藏职位'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
