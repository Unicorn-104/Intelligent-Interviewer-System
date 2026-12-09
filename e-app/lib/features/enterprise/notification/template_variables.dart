import 'package:flutter/foundation.dart';

/// 通知模板中的一个可插入变量。
///
/// 数据库仍保存 `${key}`，但界面只展示 [label]，避免让普通用户直接编辑代码式占位符。
@immutable
class TemplateVariable {
  const TemplateVariable({
    required this.key,
    required this.label,
    required this.sample,
    required this.group,
  });

  final String key;
  final String label;
  final String sample;
  final String group;
}

/// 常用变量按业务分组，编辑页和“全部变量”面板共用。
const List<TemplateVariable> templateVariables = [
  TemplateVariable(
    key: 'candidate_name',
    label: '候选人姓名',
    sample: '张同学',
    group: '候选人',
  ),
  TemplateVariable(
    key: 'company_name',
    label: '企业名称',
    sample: '示例科技',
    group: '企业 / 岗位',
  ),
  TemplateVariable(
    key: 'position_name',
    label: '岗位名称',
    sample: 'Flutter 工程师',
    group: '企业 / 岗位',
  ),
  TemplateVariable(
    key: 'stage_name',
    label: '面试阶段',
    sample: '技术面试',
    group: '面试',
  ),
  TemplateVariable(
    key: 'interview_time',
    label: '面试时间',
    sample: '2026-12-10 10:00',
    group: '面试',
  ),
  TemplateVariable(
    key: 'meeting_url',
    label: '会议链接',
    sample: 'https://meeting.example.com/abc',
    group: '面试',
  ),
  TemplateVariable(
    key: 'reminder_lead_minutes',
    label: '提前提醒分钟',
    sample: '5',
    group: '面试',
  ),
  TemplateVariable(
    key: 'salary_offer',
    label: '薪资范围',
    sample: '15-20K',
    group: 'Offer',
  ),
  TemplateVariable(
    key: 'deadline',
    label: '回复截止时间',
    sample: '2026-12-12 18:00',
    group: 'Offer',
  ),
  TemplateVariable(
    key: 'start_time',
    label: '开始时间',
    sample: '2026-12-10 10:00',
    group: '笔试',
  ),
  TemplateVariable(
    key: 'end_time',
    label: '结束时间',
    sample: '2026-12-10 11:00',
    group: '笔试',
  ),
  TemplateVariable(
    key: 'exam_url',
    label: '笔试链接',
    sample: 'https://example.com/exam/123',
    group: '笔试',
  ),
  TemplateVariable(
    key: 'paper_name',
    label: '试卷名称',
    sample: '产品经理笔试卷',
    group: '笔试',
  ),
  TemplateVariable(
    key: 'duration_min',
    label: '考试时长',
    sample: '60',
    group: '笔试',
  ),
  TemplateVariable(
    key: 'device_token',
    label: '副机位 Token',
    sample: 'A1B2C3',
    group: '笔试',
  ),
  TemplateVariable(key: 'score', label: '笔试分数', sample: '86', group: '笔试'),
  TemplateVariable(key: 'result', label: '笔试结果', sample: '通过', group: '笔试'),
  TemplateVariable(
    key: 'next_step',
    label: '后续安排',
    sample: '请留意面试通知',
    group: '笔试',
  ),
  TemplateVariable(
    key: 'result_text',
    label: '认证结果',
    sample: '已通过',
    group: '认证 / 活动',
  ),
  TemplateVariable(
    key: 'reject_reason',
    label: '驳回原因',
    sample: '证件照片不够清晰',
    group: '认证 / 活动',
  ),
  TemplateVariable(
    key: 'activity_title',
    label: '活动标题',
    sample: '年末招聘专场',
    group: '认证 / 活动',
  ),
  TemplateVariable(
    key: 'activity_desc',
    label: '活动说明',
    sample: '名企岗位限时开放',
    group: '认证 / 活动',
  ),
  TemplateVariable(
    key: 'jump_url',
    label: '活动链接',
    sample: 'https://example.com/activity',
    group: '认证 / 活动',
  ),
  TemplateVariable(
    key: 'node_name',
    label: '审批节点',
    sample: '部门负责人审批',
    group: '其他',
  ),
  TemplateVariable(
    key: 'survey_url',
    label: '满意度链接',
    sample: 'https://example.com/survey/abcd',
    group: '其他',
  ),
];

final Map<String, TemplateVariable> templateVariableByKey = {
  for (final variable in templateVariables) variable.key: variable,
};

final Map<String, TemplateVariable> templateVariableByLabel = {
  for (final variable in templateVariables) variable.label: variable,
};

/// 编辑页默认展示的常用变量，避免首屏被全部变量占满。
const _defaultCommonKeys = [
  'candidate_name',
  'position_name',
  'company_name',
  'interview_time',
  'meeting_url',
  'reminder_lead_minutes',
];

const _commonKeysByCode = <String, List<String>>{
  'offer_notify': [
    'candidate_name',
    'company_name',
    'position_name',
    'salary_offer',
    'deadline',
  ],
  'offer_approval': ['candidate_name', 'node_name', 'company_name'],
  'exam_invite': [
    'candidate_name',
    'position_name',
    'start_time',
    'end_time',
    'exam_url',
  ],
  'exam_remind': ['candidate_name', 'position_name', 'start_time'],
  'exam_device_remind': [
    'candidate_name',
    'position_name',
    'device_token',
    'start_time',
  ],
  'exam_result': [
    'candidate_name',
    'position_name',
    'score',
    'result',
    'next_step',
  ],
  'verify_result': ['candidate_name', 'result_text', 'reject_reason'],
  'marketing_push': ['activity_title', 'activity_desc', 'jump_url'],
  'satisfaction_survey': ['candidate_name', 'company_name', 'survey_url'],
};

List<TemplateVariable> commonVariablesForCode(String? code) {
  final keys = _commonKeysByCode[code] ?? _defaultCommonKeys;
  return [
    for (final key in keys)
      if (templateVariableByKey[key] != null) templateVariableByKey[key]!,
  ];
}

final List<TemplateVariable> commonTemplateVariables = commonVariablesForCode(
  null,
);

final RegExp _backendPlaceholder = RegExp(r'\$\{([^}]+)\}');
final RegExp _friendlyPlaceholder = RegExp(r'【([^】]+)】');

/// 把后端 `${candidate_name}` 转为编辑器展示的 `【候选人姓名】`。
String templateToFriendly(String raw) {
  return raw.replaceAllMapped(_backendPlaceholder, (match) {
    final key = match.group(1)?.trim() ?? '';
    final variable = templateVariableByKey[key];
    return '【${variable?.label ?? key}】';
  });
}

/// 把编辑器中的 `【候选人姓名】` 还原为后端 `${candidate_name}`。
String friendlyToTemplate(String text) {
  return text.replaceAllMapped(_friendlyPlaceholder, (match) {
    final label = match.group(1)?.trim() ?? '';
    final variable = templateVariableByLabel[label];
    final key = variable?.key ?? label;
    return '\${$key}';
  });
}

/// 列表/预览：把后端变量替换为可直接阅读的示例值。
String templateSample(String raw) {
  return raw.replaceAllMapped(_backendPlaceholder, (match) {
    final key = match.group(1)?.trim() ?? '';
    final variable = templateVariableByKey[key];
    return variable?.sample ?? '【$key】';
  });
}

/// 编辑页：把用户看到的 `【候选人姓名】` 替换为示例值。
String friendlySample(String text) {
  return text.replaceAllMapped(_friendlyPlaceholder, (match) {
    return templateVariableByLabel[match.group(1)?.trim()]?.sample ?? '';
  });
}
