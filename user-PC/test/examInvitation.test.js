import test from 'node:test'
import assert from 'node:assert/strict'
import { parseExamInvitation } from '../src/utils/examInvitation.js'

const absolute = '【笔试邀请·Java后端笔试试卷】Java工程师，作答时间 2026-11-26 10:00 ~ 2026-11-26 11:00，试卷时长 60 分钟。请点击链接进入：https://app.local/user/exam?scheduleId=12'

test('解析笔试邀请卡片并提取试卷、说明和场次', () => {
  assert.deepEqual(parseExamInvitation(absolute), {
    scheduleId: 12,
    paperName: 'Java后端笔试试卷',
    detail: 'Java工程师，作答时间 2026-11-26 10:00 ~ 2026-11-26 11:00，试卷时长 60 分钟'
  })
  assert.deepEqual(parseExamInvitation(absolute.replace('https://app.local/user/exam', '/exam')), {
    scheduleId: 12,
    paperName: 'Java后端笔试试卷',
    detail: 'Java工程师，作答时间 2026-11-26 10:00 ~ 2026-11-26 11:00，试卷时长 60 分钟'
  })
})

test('拒绝非笔试邀请、非 /exam 链接和非法场次', () => {
  assert.equal(parseExamInvitation('普通聊天消息'), null)
  assert.equal(parseExamInvitation(absolute.replace('/exam?', '/jobs?')), null)
  assert.equal(parseExamInvitation(absolute.replace('scheduleId=12', 'scheduleId=abc')), null)
  assert.equal(parseExamInvitation(absolute.replace('scheduleId=12', 'scheduleId=0')), null)
  assert.equal(parseExamInvitation('【笔试邀请】没有链接'), null)
  assert.equal(parseExamInvitation(undefined), null)
})

test('邀请中的帮助链接不挡住后面的考试链接，链接结尾中文标点正常识别', () => {
  const content = '【笔试邀请·综合笔试】说明：https://example.invalid/help。请点击链接进入：https://example.invalid/user/exam?scheduleId=12。请准时参加'
  const invitation = parseExamInvitation(content)
  assert.equal(invitation?.scheduleId, 12)
  assert.equal(invitation.paperName, '综合笔试')
  for (const suffix of ['。', '，请参加', '！', '；', '）', ').', '】']) {
    assert.equal(parseExamInvitation(absolute + suffix)?.scheduleId, 12, suffix)
  }
})

test('部署路径和历史相对入口都归一为本站考试场次', () => {
  for (const path of ['/exam', '/user/exam', '/agent/exam', '/user/agent/exam', '/user/exam/']) {
    assert.equal(parseExamInvitation(`【笔试邀请】进入考试：${path}?scheduleId=12`)?.scheduleId, 12, path)
    assert.equal(parseExamInvitation(`【笔试邀请】进入考试：https://example.invalid${path}?scheduleId=12`)?.scheduleId, 12, path)
  }
})

test('拒绝重复场次、伪造考试路径和带凭据链接，不跳到错误考试', () => {
  for (const target of [
    'https://example.invalid/not-exam/exam?scheduleId=12',
    'https://example.invalid/user/exam?scheduleId=12&scheduleId=13',
    'https://example.invalid/user/exam?scheduleId=12&scheduleId=12',
    'https://user:password@example.invalid/exam?scheduleId=12',
    'https://example.invalid/exam?scheduleId=9007199254740993'
  ]) {
    assert.equal(parseExamInvitation(`【笔试邀请】进入考试：${target}`), null, target)
  }
})
