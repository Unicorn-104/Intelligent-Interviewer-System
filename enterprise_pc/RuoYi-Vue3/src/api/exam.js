import request from '@/utils/request'

// ==================== 题库 ====================

export function listQuestions(query) {
  return request({
    url: '/enterprise/exam/questions',
    method: 'get',
    params: query
  })
}

export function getQuestion(questionId) {
  return request({
    url: `/enterprise/exam/questions/${questionId}`,
    method: 'get'
  })
}

export function createQuestion(data) {
  return request({
    url: '/enterprise/exam/questions',
    method: 'post',
    data
  })
}

export function updateQuestion(questionId, data) {
  return request({
    url: `/enterprise/exam/questions/${questionId}`,
    method: 'put',
    data
  })
}

export function deleteQuestion(questionId) {
  return request({
    url: `/enterprise/exam/questions/${questionId}`,
    method: 'delete'
  })
}

/** 补全空解析（已有解析不覆盖，平台题库也可补全） */
export function fillQuestionAnalysis(questionId, analysis) {
  return request({
    url: `/enterprise/exam/questions/${questionId}/analysis`,
    method: 'put',
    data: { analysis }
  })
}

/** AI 补全答案解析，并校验题目是否正确 */
export function aiExamAnalysis(data) {
  return request({
    url: '/enterprise/exam/questions/ai-analysis',
    method: 'post',
    data,
    timeout: 90000
  })
}

export function getExamAnalysisSettings() {
  return request({ url: '/system/enterprise/settings/integrations', method: 'get' })
}

export function updateExamAnalysisSettings(forceRegenerate) {
  return request({
    url: '/system/enterprise/settings/integrations',
    method: 'put',
    data: { forceRegenerate }
  })
}

// ==================== 试卷 ====================

export function listPapers(positionId) {
  return request({
    url: '/enterprise/exam/papers',
    method: 'get',
    params: { positionId }
  })
}

export function getPaper(paperId) {
  return request({
    url: `/enterprise/exam/papers/${paperId}`,
    method: 'get'
  })
}

export function createPaper(data) {
  return request({
    url: '/enterprise/exam/papers',
    method: 'post',
    data
  })
}

export function updatePaper(paperId, data) {
  return request({
    url: `/enterprise/exam/papers/${paperId}`,
    method: 'put',
    data
  })
}

/** 启用/禁用试卷（status：1 启用，0 禁用） */
export function updatePaperStatus(paperId, status) {
  return request({
    url: `/enterprise/exam/papers/${paperId}/status`,
    method: 'put',
    data: { status }
  })
}

export function deletePaper(paperId) {
  return request({
    url: `/enterprise/exam/papers/${paperId}`,
    method: 'delete'
  })
}

export function drawPreview(rule) {
  return request({
    url: '/enterprise/exam/papers/draw-preview',
    method: 'post',
    data: rule
  })
}

/** Agent 命题规划：生成知识点覆盖计划（可在前端编辑） */
export function aiPlanPaper(data) {
  return request({
    url: '/enterprise/exam/papers/ai-plan',
    method: 'post',
    data,
    timeout: 120000
  })
}

/** Agent 组卷预览：AI 生成题目或从现有题库抽题（不落库） */
export function aiPreviewPaper(data) {
  return request({
    url: '/enterprise/exam/papers/ai-preview',
    method: 'post',
    data,
    timeout: 600000
  })
}

/** 保存 Agent 组卷结果（题目可编辑；saveToBank=true 时写入企业题库） */
export function aiSavePaper(data) {
  return request({
    url: '/enterprise/exam/papers/ai-save',
    method: 'post',
    data,
    timeout: 60000
  })
}

// ==================== 考试安排 ====================

export function listSchedules(query) {
  return request({
    url: '/enterprise/exam/schedules',
    method: 'get',
    params: query
  })
}

export function getSchedule(scheduleId) {
  return request({
    url: `/enterprise/exam/schedules/${scheduleId}`,
    method: 'get'
  })
}

export function createSchedule(data) {
  return request({
    url: '/enterprise/exam/schedules',
    method: 'post',
    data
  })
}

export function updateSchedule(scheduleId, data) {
  return request({
    url: `/enterprise/exam/schedules/${scheduleId}`,
    method: 'put',
    data
  })
}

export function cancelSchedule(scheduleId) {
  return request({
    url: `/enterprise/exam/schedules/${scheduleId}/cancel`,
    method: 'post'
  })
}

/** 将候选人加入笔试场次（重复加入幂等；返回 assigned/skipped/rejected） */
export function assignExamCandidates(scheduleId, data) {
  return request({
    url: `/enterprise/exam/schedules/${scheduleId}/candidates`,
    method: 'post',
    data
  })
}

// ==================== 笔试通知 ====================

export function saveNotifyConfig(scheduleId, data) {
  return request({
    url: `/enterprise/exam/schedules/${scheduleId}/notify-config`,
    method: 'put',
    data
  })
}

export function listNotifyTargets(scheduleId) {
  return request({
    url: `/enterprise/exam/schedules/${scheduleId}/notify-targets`,
    method: 'get'
  })
}

export function sendExamNotify(scheduleId, data) {
  return request({
    url: `/enterprise/exam/schedules/${scheduleId}/notify`,
    method: 'post',
    data
  })
}

// ==================== 双机位监考 ====================

export function listOngoingExams() {
  return request({
    url: '/enterprise/exam/monitor/ongoing',
    method: 'get'
  })
}

export function getExamProctorToken(recordId) {
  return request({
    url: `/enterprise/exam/monitor/record/${recordId}/token`,
    method: 'get'
  })
}

// 监考总览卡片：按「考生 × 场次」聚合未开始/进行中/已结束/已取消
export function listMonitorOverview(query) {
  return request({
    url: '/enterprise/exam/monitor/overview',
    method: 'get',
    params: query
  })
}

// 笔试通知卡片：按考试安排+候选人查询最新考试记录状态（无记录=待开始）
export function getScheduleExamStatus(scheduleId, candidateUserId) {
  return request({
    url: `/enterprise/exam/monitor/schedule/${scheduleId}`,
    method: 'get',
    params: { candidateUserId }
  })
}

// ==================== 成绩报告与判分 ====================

export function listExamResults(query) {
  return request({
    url: '/enterprise/exam/results',
    method: 'get',
    params: query
  })
}

export function getExamResult(recordId) {
  return request({
    url: `/enterprise/exam/results/${recordId}`,
    method: 'get'
  })
}

export function gradeSubjective(recordId, data) {
  return request({
    url: `/enterprise/exam/results/${recordId}/subjective`,
    method: 'put',
    data
  })
}

export function getExamAiReport(recordId) {
  return request({
    url: `/enterprise/exam/results/${recordId}/ai-report`,
    method: 'get'
  })
}

export function generateExamAiReport(recordId) {
  return request({
    url: `/enterprise/exam/results/${recordId}/ai-report`,
    method: 'post'
  })
}

// 笔试录制状态与签名回放地址（每次打开详情重新签发）
export function getExamRecording(recordId) {
  return request({
    url: `/enterprise/exam/records/${recordId}/recording`,
    method: 'get'
  })
}
