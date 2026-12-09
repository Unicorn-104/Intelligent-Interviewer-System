import '../../../api/home_api.dart' as home_api;
import '../../../api/jobs_api.dart' as jobs_api;
import '../../../api/schedule_api.dart' as schedule_api;
import '../../../core/network/api_exception.dart';
import '../talent/data/talent_detail_data_source.dart';
import 'home_models.dart';
import 'models/home_activity.dart';

typedef HomeJobLoader = Future<List<Map<String, dynamic>>> Function({
  String? keyword,
  String? dept,
  int? status,
  required int pageNum,
  required int pageSize,
});
typedef HomeInterviewLoader = Future<List<Map<String, dynamic>>> Function({
  int? status,
  String? from,
  String? to,
  required int pageNum,
  required int pageSize,
});

/// Aggregates existing API functions and maps fields. No HTTP client lives here.
class HomeDataSource {
  HomeDataSource({
    Future<Map<String, dynamic>> Function()? overviewLoader,
    Future<Map<String, dynamic>> Function()? userLoader,
    Future<Map<String, dynamic>> Function()? companyLoader,
    Future<int> Function()? unreadLoader,
    Future<Map<String, dynamic>> Function()? todayLoader,
    Future<Map<String, dynamic>> Function({String? cursor})? activitiesLoader,
    HomeJobLoader? jobsLoader,
    HomeInterviewLoader? interviewsLoader,
    DateTime Function()? clock,
  }) : _overview = overviewLoader ?? home_api.getOverview,
       _user = userLoader ?? home_api.getCurrentUserInfo,
       _company = companyLoader ?? jobs_api.getJobPublishingOptions,
       _unread = unreadLoader ?? home_api.getNoticeUnreadCount,
       _today = todayLoader ?? home_api.getHomeToday,
       _activities = activitiesLoader ?? home_api.getRecruitmentActivities,
       _jobs = jobsLoader ?? jobs_api.listJobs,
       _interviews = interviewsLoader ?? schedule_api.listInterviews,
       _clock = clock ?? DateTime.now;

  TalentDetailDataSource get candidateActionsSource =>
      const TalentDetailDataSource();

  static const pageSize = 20;
  final Future<Map<String, dynamic>> Function() _overview;
  final Future<Map<String, dynamic>> Function() _user;
  final Future<Map<String, dynamic>> Function() _company;
  final Future<int> Function() _unread;
  final Future<Map<String, dynamic>> Function() _today;
  final Future<Map<String, dynamic>> Function({String? cursor}) _activities;
  final HomeJobLoader _jobs;
  final HomeInterviewLoader _interviews;
  final DateTime Function() _clock;

  Future<HomeIdentity> loadIdentity() async {
    final results = await Future.wait([_user(), _company()]);
    final company = results[1]['company'];
    if (company is! Map || homeText(company['name'], '').isEmpty) {
      throw const ApiException('企业信息暂不可用，请重试');
    }
    return HomeIdentity(
      company: '${company['name']}'.trim(),
      nickname: homeText(results[0]['nickName'], '招聘伙伴'),
    );
  }

  DateTime get now => _clock();

  Future<int> loadUnread() => _unread();

  Future<HomeTodayOverview> loadToday() async =>
      HomeTodayOverview.fromJson(await _today());

  Future<HomeActivityPageData> loadActivities({String? cursor}) async =>
      HomeActivityPageData.fromJson(await _activities(cursor: cursor));

  Future<HomeStats> loadStats() async {
    final response = await _overview();
    final stats = response['stats'];
    if (stats is! Map) throw const ApiException('统计数据暂不可用，请重试');
    return HomeStats.fromMap(Map<String, dynamic>.from(stats));
  }

  Future<HomePageSlice<HomeApplication>> loadApplications({
    int page = 1,
  }) async {
    final rows = await _jobs(pageNum: page, pageSize: pageSize);
    return HomePageSlice(
      rows.map((row) => HomeApplication(Map.unmodifiable(row))).toList(),
      nextPage: rows.length < pageSize ? null : page + 1,
    );
  }

  /// Loads the entire selected day, including earlier and completed records.
  Future<List<HomeInterview>> loadInterviewsOn(DateTime day) async {
    final date =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final items = <String, HomeInterview>{};
    final signatures = <String>{};
    var page = 1;
    while (true) {
      final rows = await _interviews(
        from: '$date 00:00:00',
        to: '$date 23:59:59',
        pageNum: page,
        pageSize: pageSize,
      );
      if (rows.length > pageSize) {
        throw const ApiException('面试日程分页异常，请重试');
      }
      final signature = rows
          .map(
            (row) =>
                '${row['appointmentId']}-${row['startTime']}-${row['status']}',
          )
          .join('|');
      if (rows.isNotEmpty && !signatures.add(signature)) {
        throw const ApiException('面试日程暂时无法继续加载，请重试');
      }
      for (final row in rows) {
        final item = HomeInterview.onDay(row, day);
        if (item != null) items[item.id] = item;
      }
      if (rows.length < pageSize) break;
      page++;
    }
    return items.values.toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  /// Full schedule, including historical, cancelled and completed appointments.
  /// Bounds are calendar days in the server's UTC+8 timezone.
  Future<HomePageSlice<HomeInterview>> loadSchedule({
    int page = 1,
    DateTime? from,
    DateTime? to,
  }) async {
    String date(DateTime day) =>
        '${day.year}-${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final rows = await _interviews(
      from: from == null ? null : '${date(from)} 00:00:00',
      to: to == null ? null : '${date(to)} 23:59:59',
      pageNum: page,
      pageSize: pageSize,
    );
    if (rows.length > pageSize) {
      throw const ApiException('面试日程分页异常，请重试');
    }
    final items = <String, HomeInterview>{};
    for (final row in rows) {
      final item = HomeInterview.fromMap(row);
      if (item == null) continue;
      final day = item.startTime.toUtc().add(const Duration(hours: 8));
      final wallDay = DateTime.utc(day.year, day.month, day.day);
      if (from != null &&
          wallDay.isBefore(DateTime.utc(from.year, from.month, from.day))) {
        continue;
      }
      if (to != null &&
          wallDay.isAfter(DateTime.utc(to.year, to.month, to.day))) {
        continue;
      }
      items[item.id] = item;
    }
    return HomePageSlice(
      items.values.toList()..sort((a, b) => a.startTime.compareTo(b.startTime)),
      nextPage: rows.length < pageSize ? null : page + 1,
    );
  }

  Future<HomePageSlice<HomeInterview>> loadInterviews({
    int page = 1,
    int minimum = 3,
    DateTime? from,
  }) async {
    final boundary = from ?? _clock();
    final formatted = HomeInterview.formatServerTime(boundary);
    final items = <String, HomeInterview>{};
    var current = page;
    int? next;
    String? previousPage;
    do {
      final rows = await _interviews(
        from: formatted,
        pageNum: current,
        pageSize: pageSize,
      );
      final signature = rows
          .map(
            (row) =>
                '${row['appointmentId']}-${row['startTime']}-${row['status']}',
          )
          .join('|');
      if (rows.isNotEmpty && signature == previousPage) {
        throw const ApiException('面试列表暂时无法继续加载，请重试');
      }
      previousPage = signature;
      for (final row in rows) {
        final item = HomeInterview.upcoming(row, boundary);
        if (item != null) items[item.id] = item;
      }
      next = rows.length < pageSize ? null : current + 1;
      current++;
    } while (items.length < minimum && next != null);
    final sorted = items.values.toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return HomePageSlice(sorted, nextPage: next);
  }
}
