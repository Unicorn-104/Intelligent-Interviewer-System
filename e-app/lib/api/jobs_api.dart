/// 企业 APP - 模块一（岗位管理与人才库）：岗位管理接口。
///
/// 依据《业务功能分析》UC-01（发布岗位并生成 JD 画像）。
///
/// P7 联调状态：已对接真实后端接口（EnterpriseJobController）
/// 请求统一走 lib/core/network/enterprise_api_client.dart（dio 封装，
/// Token 自动注入 + 统一错误处理，页面 catch ApiException 展示友好提示）。

library;

import '../../core/network/api_exception.dart';
import '../../core/network/enterprise_api_client.dart';

/// UC-01：岗位列表（关键词/部门/状态筛选 + 分页）。
/// 已对接：GET /system/enterprise/jobs/list（TableDataInfo 解包 rows）
Future<List<Map<String, dynamic>>> listJobs({
  String? keyword,
  String? dept,
  int? status,
  int pageNum = 1,
  int pageSize = 20,
}) async {
  final response = await EnterpriseApiClient().get(
    '/system/enterprise/jobs/list',
    query: {
      'keyword': keyword,
      'dept': dept,
      'status': status,
      'pageNum': pageNum,
      'pageSize': pageSize,
    },
  );
  return (response['rows'] as List?)
          ?.map((item) => Map<String, dynamic>.from(item as Map))
          .toList() ??
      const <Map<String, dynamic>>[];
}

/// UC-01：岗位详情。
/// 已对接：GET /system/enterprise/jobs/{posId}
Future<Map<String, dynamic>> getJobDetail(int positionId) async {
  final response = await EnterpriseApiClient().get(
    '/system/enterprise/jobs/$positionId',
  );
  return Map<String, dynamic>.from(response['data'] as Map? ?? const {});
}

/// UC-01：发布完整岗位，返回新岗位 ID 和发布状态。
/// 已对接：POST /system/enterprise/jobs
Future<Map<String, dynamic>> createJob(Map<String, Object?> body) async {
  final response = await EnterpriseApiClient().post(
    '/system/enterprise/jobs',
    body: body,
  );
  return Map<String, dynamic>.from(response['data'] as Map? ?? const {});
}

/// 更新当前企业的已有岗位，保留岗位状态与招聘流程。
Future<Map<String, dynamic>> updateJob(
  int positionId,
  Map<String, Object?> body,
) async {
  final response = await EnterpriseApiClient().put(
    '/system/enterprise/jobs/$positionId',
    body: body,
  );
  return Map<String, dynamic>.from(response['data'] as Map? ?? const {});
}

/// 发布前读取当前账号所属企业及已有部门。
Future<Map<String, dynamic>> getJobPublishingOptions() async {
  final response = await EnterpriseApiClient().get(
    '/system/enterprise/jobs/publishing-options',
  );
  return Map<String, dynamic>.from(response['data'] as Map? ?? const {});
}

/// UC-01：岗位上线/下线。
/// 已对接：PUT /system/enterprise/jobs/{posId}/status/{status}
Future<void> changeJobStatus(int positionId, int status) async {
  await EnterpriseApiClient().put(
    '/system/enterprise/jobs/$positionId/status/$status',
  );
}

/// UC-01：部门列表。
/// 已对接：GET /system/enterprise/jobs/departments
Future<List<Map<String, dynamic>>> listDepartments() async {
  final response = await EnterpriseApiClient().get(
    '/system/enterprise/jobs/departments',
  );
  return (response['data'] as List?)
          ?.map((item) => Map<String, dynamic>.from(item as Map))
          .toList() ??
      const <Map<String, dynamic>>[];
}

/// UC-01：多阶段面试招聘流程查看。
/// 已对接：GET /system/enterprise/jobs/{posId}/workflow
Future<Map<String, dynamic>> getJobWorkflow(int positionId) async {
  final response = await EnterpriseApiClient().get(
    '/system/enterprise/jobs/$positionId/workflow',
  );
  return Map<String, dynamic>.from(response['data'] as Map? ?? const {});
}

/// UC-01：多阶段面试招聘流程保存。
/// 已对接：PUT /system/enterprise/jobs/{posId}/workflow
Future<void> saveJobWorkflow(int positionId, Map<String, Object?> body) async {
  await EnterpriseApiClient().put(
    '/system/enterprise/jobs/$positionId/workflow',
    body: body,
  );
}

/// 岗位综合分阶段权重：AI 初筛 + 当前流程中的每次笔试/面试/实操。
/// 已对接：GET /system/enterprise/jobs/{posId}/score-weights
Future<Map<String, dynamic>> getJobScoreWeights(int positionId) async {
  final response = await EnterpriseApiClient().get(
    '/system/enterprise/jobs/$positionId/score-weights',
  );
  return Map<String, dynamic>.from(response['data'] as Map? ?? const {});
}

/// 保存岗位综合分阶段权重，items 必须覆盖当前全部评分项且合计 100%。
/// 已对接：PUT /system/enterprise/jobs/{posId}/score-weights
Future<Map<String, dynamic>> saveJobScoreWeights(
  int positionId,
  List<Map<String, Object?>> items,
) async {
  final response = await EnterpriseApiClient().put(
    '/system/enterprise/jobs/$positionId/score-weights',
    body: {'items': items},
  );
  return Map<String, dynamic>.from(response['data'] as Map? ?? const {});
}

/// UC-01：删除岗位（连同该岗位的投递、面试、笔试等相关业务数据一并删除，界面二次确认）。
/// 已对接：DELETE /system/enterprise/jobs/{posId}
Future<void> deleteJob(int positionId) async {
  await EnterpriseApiClient().delete('/system/enterprise/jobs/$positionId');
}

/// 求职者端岗位详情（岗位预览复用，读取求职者视角的最新展示数据）。
/// 已对接：GET /agent/v1/jobs/{jobId}
Future<Map<String, dynamic>> getCandidateJobPreview(int positionId) async {
  final response = await EnterpriseApiClient().get(
    '/agent/v1/jobs/$positionId',
  );
  final data = response['data'];
  if (data is! Map) {
    throw const ApiException('岗位预览数据格式不正确');
  }
  return Map<String, dynamic>.from(data);
}
