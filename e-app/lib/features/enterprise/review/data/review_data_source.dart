import '../../../../api/review_api.dart';

/// 终审页的数据入口。页面默认使用真实接口，测试可注入假实现。
class ReviewDataSource {
  const ReviewDataSource();

  Future<List<Map<String, dynamic>>> list({
    required String state,
    int pageNum = 1,
    int pageSize = 20,
  }) => listPendingReviews(state: state, pageNum: pageNum, pageSize: pageSize);

  Future<Map<String, dynamic>> detail(int sessionId) =>
      getReviewDetail(sessionId);

  Future<Map<String, dynamic>> retryReport(int sessionId) =>
      retryReviewReport(sessionId);

  Future<Map<String, dynamic>> confirm(
    int sessionId, {
    bool? isFinal,
    int? recommendation,
    String? comment,
  }) => confirmReview(
    sessionId,
    isFinal: isFinal,
    recommendation: recommendation,
    comment: comment,
  );

  Future<Map<String, dynamic>> adjust(
    int sessionId,
    Map<String, double> scores, {
    bool? isFinal,
    int? recommendation,
    String? comment,
  }) => adjustReview(
    sessionId,
    scores,
    isFinal: isFinal,
    recommendation: recommendation,
    comment: comment,
  );

  Future<Map<String, dynamic>> reject(int sessionId, {String? reason}) =>
      rejectReview(sessionId, reason: reason);

  Future<Map<String, dynamic>> cascade(int sessionId) =>
      triggerCascadeNextRound(sessionId);
}
