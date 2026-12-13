<script setup>
import { resolveResourceUrl } from "@/utils/resourceUrl"
import { ref, computed, nextTick, onBeforeUnmount, onMounted, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import { Search, Video, Play, Zap, Smile, Paperclip, Camera, Send, Settings2, FileText, Bell, Copy, MessageSquareText, CalendarClock, Clock3, ShieldCheck } from '@/views/enterprise/components/icons'
import MiniAvatar from '@/views/enterprise/components/MiniAvatar.vue'
import { listSessions, listMessages, sendMessage, readSession, readAll, uploadAttachment, listQuickReplies, saveQuickReply, deleteQuickReply, suggestQuickReplies } from '@/api/system/im'
import { candidateAppBase } from '@/utils/appLink'
import { createRoomLink, listCandidatePositions, listInterviewers, listInterviewerNotices, respondInterviewNotice, notifyPrimaryConflict, verifyRoomToken } from '@/api/system/conference'
import { listSurveyTemplates, sendSurvey } from '@/api/survey'
import { listPapers, listSchedules, createSchedule, getScheduleExamStatus, assignExamCandidates } from '@/api/exam'
import { refreshUnread, totalUnread } from '@/views/enterprise/store/unread'
import { match as pinyinMatch } from 'pinyin-pro'
import BaseModal from '@/views/enterprise/components/BaseModal.vue'
import ScheduleConfigFields from '../exam/components/ScheduleConfigFields.vue'
import { schedulePayload } from '../exam/scheduleForm'

const route = useRoute()
const router = useRouter()
// 顶栏全局搜索带 ?keyword= 进入消息页时，直接筛选会话列表
const keyword = ref(typeof route.query.keyword === 'string' ? route.query.keyword : '')
const input = ref('')
const scroller = ref()
const inputEl = ref()
const fileInput = ref()
const imageInput = ref()
const emojiOpen = ref(false)
const loading = ref(false)
let refreshTimer

const conversations = ref([])
const messages = ref([])
const activeId = ref(null)
// 从候选人页"发起对话"进入的新会话（尚无 sessionId，发送首条消息后由后端创建）
const newChat = ref(null)

// 新会话态：peerId 存在且尚未建立会话时构造虚拟会话
const activeConv = computed(() => {
  if (activeId.value === SYSTEM_NOTICE_ID) return noticeConv.value
  if (activeId.value != null) return conversations.value.find(c => c.id === activeId.value) || null
  if (newChat.value) return { id: null, name: newChat.value.peerName, summary: '', avatar: '', unread: 0 }
  return null
})

// 快捷回复模板：从后端 t_im_quick_reply 加载，元素为 {id,category,content}
const templates = ref([])
async function loadTemplates() {
  const res = await listQuickReplies()
  templates.value = res.data || []
}
loadTemplates()

// AI 推荐：结合当前会话最近消息生成，不落库
const aiLoading = ref(false)
const aiSuggestions = ref([])
async function generateAiReplies() {
  const sessionId = activeId.value !== SYSTEM_NOTICE_ID ? activeId.value : null
  if (!sessionId) {
    ElMessage.warning('请选择已有消息的会话后再生成建议')
    return
  }
  aiLoading.value = true
  try {
    const res = await suggestQuickReplies(sessionId)
    aiSuggestions.value = res.data || []
    if (!aiSuggestions.value.length) ElMessage.warning('未生成建议，请重试')
  } catch (e) {
    aiSuggestions.value = []
    ElMessage.error(e?.message || 'AI 建议生成失败')
  } finally {
    aiLoading.value = false
  }
}

// 管理模板弹窗
const manageOpen = ref(false)
const editing = ref(null)
const eform = ref({ category: '', content: '' })
function openManage() { editing.value = null; eform.value = { category: '', content: '' }; manageOpen.value = true }
function startEdit(t) { editing.value = t.id; eform.value = { category: t.category, content: t.content } }
function startNew() { editing.value = null; eform.value = { category: '', content: '' } }
async function submitTpl() {
  if (!eform.value.category.trim() || !eform.value.content.trim()) { ElMessage.warning('分类与内容不能为空'); return }
  await saveQuickReply({ id: editing.value, category: eform.value.category.trim(), content: eform.value.content.trim() })
  ElMessage.success(editing.value ? '已更新' : '已新增')
  editing.value = null; eform.value = { category: '', content: '' }
  loadTemplates()
}
async function removeTpl(t) {
  if (!confirm(`确定删除该模板？\n${t.content}`)) return
  await deleteQuickReply(t.id)
  ElMessage.success('已删除')
  loadTemplates()
}

const emojis = ['😀','😄','😊','😉','👍','🙏','👌','','🤝','','❤️','😅','🤔','👏','🙌','✅','☕','']

// 会话搜索：中文直接包含匹配；英文关键词额外支持拼音全拼与首字母模糊匹配（如 lina/ln → 李娜，zghr → 张工HR）
function convMatch(text, kw) {
  if (!text) return false
  if (text.includes(kw)) return true
  if (/^[a-zA-Z]+$/.test(kw)) {
    try {
      return !!pinyinMatch(text, kw)
    } catch (e) {
      return false
    }
  }
  return false
}

const filtered = computed(() => {
  const kw = keyword.value.trim()
  const notice = noticeConv.value
  if (!kw) return [notice, ...conversations.value]
  const rest = conversations.value.filter(c => convMatch(c.name, kw) || convMatch(c.summary, kw))
  if (convMatch(notice.name, kw) || convMatch(notice.summary, kw)) return [notice, ...rest]
  return rest
})

// 种子数据里写入的失效外链（DNS 无法解析）会导致浏览器报 ERR_NAME_NOT_RESOLVED，
// 这里直接返回空串，交给 MiniAvatar 降级为首字母头像
const DEAD_AVATAR_HOSTS = ['cdn.recruitai.com']

function resolveUrl(p) {
  if (!p) return ''
  if (p.startsWith('http')) {
    try {
      if (DEAD_AVATAR_HOSTS.includes(new URL(p).host)) return ''
    } catch (e) {
      return ''
    }
    return p
  }
  return import.meta.env.VITE_APP_BASE_API + p
}

// 聊天附件地址：按当前部署的接口前缀拼接；历史消息里若写死了别的端地址
// （如 http://127.0.0.1:5180/dev-api/profile/...），也还原成当前部署可访问的地址
function attachmentUrl(p) {
  return resolveResourceUrl(p, import.meta.env.VITE_APP_BASE_API)
}

// yyyy-MM-dd HH:mm:ss -> 今天显示 HH:mm，昨天显示 昨天 HH:mm，其余 MM-DD
function fmtTime(s) {
  if (!s) return ''
  const d = new Date(s.replace(/-/g, '/'))
  const now = new Date()
  const hm = String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0')
  if (d.toDateString() === now.toDateString()) return hm
  const yest = new Date(now.getTime() - 86400000)
  if (d.toDateString() === yest.toDateString()) return '昨天 ' + hm
  return String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0')
}

function scrollToBottom() {
  nextTick(() => { if (scroller.value) scroller.value.scrollTop = scroller.value.scrollHeight })
}

// 将文本消息中的 http(s) 链接拆分为可点击片段，普通聊天消息里的链接可直接打开
// 历史消息可能只存了相对路径（早期版本未拼接候选人端地址），渲染时按候选人端地址补全
function linkParts(text) {
  if (!text) return []
  const parts = []
  const re = /(https?:\/\/[^\s]+|\/(?:conference-join|survey-fill)\?[^\s]+)/g
  let last = 0
  let m
  while ((m = re.exec(text))) {
    if (m.index > last) parts.push({ text: text.slice(last, m.index) })
    const raw = m[0]
    // 相对链接补全为完整地址，展示文字也使用完整地址，与满意度调研消息保持一致
    const href = raw.startsWith('/') ? (candidateBase ? candidateBase + raw : '') : raw
    parts.push(href ? { text: href, href } : { text: raw })
    last = m.index + raw.length
  }
  if (last < text.length) parts.push({ text: text.slice(last) })
  return parts
}

// ---------- 面试邀请消息（type=1，内容以【面试邀请 开头） ----------
// 去掉旧阶段名/旧卡片标签遗留的「无AI纯人工」后缀
function cleanInterviewTag(value) {
  return String(value || '')
    .trim()
    .replace(/\s*[·•]?\s*无\s*AI\s*(?:[·•]\s*)?纯人工\s*$/i, '')
    .replace(/[·•\s]+$/, '')
    .trim()
}

// 与候选人端约定同一条文本，PC 端解析后以卡片展示，不改变原始消息内容
function parseInvite(text) {
  if (!text || !text.startsWith('【面试邀请')) return null
  const end = text.indexOf('】')
  if (end < 0) return null
  const tags = cleanInterviewTag(text.slice(5, end)).split('·').map(t => t.trim()).filter(Boolean)
  let rest = text.slice(end + 1)
  const link = rest.match(/https?:\/\/\S+/)?.[0] || ''
  rest = rest.replace(/https?:\/\/\S+/, '')
  // 新发送的邀请携带预约时间；历史消息没有该段，按原样展示
  const timeMatch = rest.match(/(?:面试|预约)时间[:：]\s*(.+?)(?=\s*视频面试|[，,]|$)/)
  const time = timeMatch ? timeMatch[1].trim() : ''
  if (timeMatch) rest = rest.replace(timeMatch[0], '')
  return { tags, desc: rest.replace(/视频面试.*$/, '').trim(), link, time }
}

// ---------- 在线笔试通知卡片（type=1，内容以【在线笔试】开头） ----------
// 消息正文含 ?scheduleId= 链接；卡片按该安排下候选人的最新考试记录显示待开始/笔试中
function parseExam(text) {
  if (!text || !/scheduleId=\d+/.test(text)) return null
  if (!/笔试|开考时间|考试开放时间|作答时间/.test(text)) return null
  const url = text.match(/https?:\/\/\S+/)?.[0] || ''
  const scheduleId = Number((text.match(/[?&]scheduleId=(\d+)/) || [])[1])
  if (!scheduleId) return null
  // 试卷/岗位：兼容「【笔试邀请·试卷】岗位，」与「【在线笔试】岗位《试卷》，」
  let paper = ''
  let position = ''
  const inv = text.match(/^【笔试邀请[·:：](.+?)】(.*?)[，,]/)
  if (inv) { paper = inv[1].trim(); position = inv[2].trim() }
  const onl = text.match(/^【在线笔试】(.*?)《(.+?)》/)
  if (onl) { position = onl[1].trim(); paper = onl[2].trim() }
  // 时间：兼容「开考时间/考试开放时间/作答时间」，分隔符兼容 - ~ 至
  const timeMatch = text.match(/(?:开考时间|考试开放时间|作答时间)\s*[:：]?\s*(\d{4}-\d{2}-\d{2}\s+[\d:]{5,8})\s*[-~至]\s*(\d{4}-\d{2}-\d{2}\s+[\d:]{5,8})/)
  const durMatch = text.match(/试卷时长\s*(\d+)\s*分钟/)
  return {
    scheduleId,
    url,
    paper,
    position,
    startAt: timeMatch ? timeMatch[1].trim() : '',
    endAt: timeMatch ? timeMatch[2].trim() : '',
    duration: durMatch ? durMatch[1] : ''
  }
}

const EXAM_STATUS = {
  pending: { text: '待开始', key: 'pending' },
  ongoing: { text: '笔试中', key: 'ongoing' },
  done: { text: '已结束', key: 'done' }
}
function examStatusOf(m) {
  const st = m.examStatus
  const s = st && st.status != null ? Number(st.status) : null
  if (s === 1) return EXAM_STATUS.ongoing
  if (s >= 2) return EXAM_STATUS.done
  return EXAM_STATUS.pending
}

// 卡片展示字段：优先取后端考试安排信息，缺失时回退消息正文解析
function examView(m) {
  const st = m.examStatus || {}
  const ex = m.exam || {}
  const timeRange = (ex.startAt && ex.endAt)
    ? `${ex.startAt} 至 ${ex.endAt}`
    : (st.scheduleStartAt ? `${st.scheduleStartAt} 至 ${st.scheduleEndAt || ''}` : '')
  return {
    position: ex.position || st.positionTitle || '',
    paper: ex.paper || st.paperName || '',
    timeRange,
    duration: ex.duration || st.durationMin || ''
  }
}

function enterExamMonitor(m) {
  const st = m.examStatus
  if (!st || Number(st.status) !== 1 || !st.recordId) return
  router.push({ path: '/enterprise/exam/proctor/room', query: { recordId: st.recordId } })
}

// 加载当前会话中全部笔试通知卡片的实时考试状态（按 scheduleId 去重，避免重复请求）
async function hydrateExamStatus() {
  const peer = peerUserId.value
  const seen = new Map()
  for (const m of messages.value) {
    if (!m.exam) continue
    const sid = m.exam.scheduleId
    if (seen.has(sid)) { m.examStatus = seen.get(sid); continue }
    let st = null
    if (peer != null) {
      try { st = (await getScheduleExamStatus(sid, peer))?.data || null } catch (e) { st = null }
    }
    seen.set(sid, st)
    m.examStatus = st
  }
}

// ---------- 岗位卡片消息（type=6，内容为 kind=job_card 的 JSON） ----------
// 求职者端/企业端 App 已按卡片渲染，PC 端此前直接把 JSON 当文本气泡展示，这里补上卡片样式
const EDU_LABEL = { 1: '中专', 2: '大专', 3: '本科', 4: '硕士', 5: '博士' }

function fmtSalary(min, max) {
  const a = Number(min)
  const b = Number(max)
  const valid = v => Number.isFinite(v) && v > 0
  const val = n => (n % 1 === 0 ? n.toFixed(0) : String(n))
  if (!valid(a) && !valid(b)) return '薪资面议'
  if (valid(a) && valid(b)) return `${val(a)}–${val(b)} 元/月`
  return valid(a) ? `${val(a)} 元/月起` : `最高 ${val(b)} 元/月`
}

// 通话记录消息：后端以 type=6 保存，内容为 kind=im_call 的 JSON，与岗位卡片同类型，需按 kind 区分
const CALL_STATUS_LABEL = { ended: '已结束', cancelled: '已取消', rejected: '已拒绝', missed: '未接听', busy: '对方忙线', ringing: '待接听', active: '通话中' }
function parseCallCard(content) {
  if (!content || content.charAt(0) !== '{') return null
  try {
    const raw = JSON.parse(content)
    if (!raw || raw.kind !== 'im_call') return null
    const video = Number(raw.mediaType) === 2 || raw.video === true
    const status = String(raw.status || '')
    const seconds = Number(raw.duration) || 0
    const durationText = seconds > 0
      ? `${Math.floor(seconds / 60)} 分 ${String(seconds % 60).padStart(2, '0')} 秒`
      : ''
    const connected = !!raw.connectedAt || seconds > 0 || status === 'ended'
    return {
      video,
      mediaText: video ? '视频通话' : '语音通话',
      status,
      statusText: CALL_STATUS_LABEL[status] || '未完成',
      statusKey: status === 'ended' ? 'done' : (['cancelled', 'rejected', 'missed', 'busy'].includes(status) ? 'rejected' : 'ongoing'),
      durationText,
      connected,
      startedAt: String(raw.startedAt || ''),
      endedAt: String(raw.endedAt || '')
    }
  } catch (e) {
    return null
  }
}

function parseJobCard(content) {
  if (!content || content.charAt(0) !== '{') return null
  try {
    const raw = JSON.parse(content)
    if (!raw || raw.kind !== 'job_card' || raw.version !== 1) return null
    const positionId = Number(raw.positionId)
    const title = String(raw.title || '').trim()
    if (!(positionId > 0) || !title) return null
    return {
      positionId,
      title,
      salary: fmtSalary(raw.salaryMin, raw.salaryMax),
      meta: [
        String(raw.city || '').trim() || '城市不限',
        String(raw.experience || '').trim() || '经验不限',
        EDU_LABEL[Number(raw.education)] || '学历不限'
      ].join(' · '),
      company: String(raw.company || '').trim() || '企业信息待完善'
    }
  } catch (e) {
    return null
  }
}

function openJob(job) {
  if (job && job.positionId) router.push('/enterprise/jobs/' + job.positionId)
}

// ---------- 面试改期卡片（type=5，内容为 kind=interview_reschedule 的 JSON） ----------
// 与候选人端/企业 App 同一契约：仅服务端改期业务生成，PC 端解析为卡片展示
const RESCHEDULE_STATUS = {
  pending: '待处理',
  changed: '已改期',
  approved: '已通过',
  rejected: '已驳回',
  cancelled: '已取消'
}

function parseInterviewCard(content) {
  if (!content || content.charAt(0) !== '{') return null
  try {
    const raw = JSON.parse(content)
    if (!raw || Number(raw.version) !== 1) return null
    if (raw.kind !== 'interview_reschedule' && raw.kind !== 'interview_card') return null
    const candidate = String(raw.candidateName || '').trim()
    const position = String(raw.positionName || '').trim()
    if (!candidate && !position) return null
    const status = String(raw.status || '').trim().toLowerCase()
    const newStart = String(raw.newStartTime || '').trim()
    const newEnd = String(raw.newEndTime || '').trim()
    return {
      candidate,
      position,
      status: RESCHEDULE_STATUS[status] || String(raw.status || '').trim(),
      statusKey: status,
      originalStartTime: String(raw.originalStartTime || '').trim(),
      newTime: newStart ? (newEnd ? `${newStart} ~ ${newEnd.slice(-8)}` : newStart) : '',
      reason: String(raw.reason || '').trim(),
      reviewNote: String(raw.reviewNote || raw.message || '').trim()
    }
  } catch (e) {
    return null
  }
}

// ---------- 面试预约通知（固定在消息中心顶部的系统会话） ----------
const SYSTEM_NOTICE_ID = '__notices__'
const NOTICE_MODE_LABEL = { 1: '纯AI', 2: 'AI + 单面试官', 3: 'AI + 多面试官', 4: '无AI纯人工' }
const notices = ref([])
const noticesLoading = ref(false)

const pendingNoticeCount = computed(() => notices.value.filter(n => Number(n.acceptStatus) === 0 && !noticeExpired(n)).length)

// 系统会话：始终置顶，未读数为待确认邀约数
const noticeConv = computed(() => ({
  id: SYSTEM_NOTICE_ID,
  system: true,
  name: '面试预约通知',
  avatar: '',
  summary: notices.value.length ? `共 ${notices.value.length} 条邀约，待确认 ${pendingNoticeCount.value} 条` : '暂无面试邀约',
  time: notices.value.length ? notices.value[0].noticeAt : '',
  unread: pendingNoticeCount.value
}))

function noticeStatusText(s) {
  return Number(s) === 1 ? '已接受' : Number(s) === 2 ? '已拒绝' : '待确认'
}

// 预约时间（结束时间）已过：不再允许回应，仅提示
function noticeExpired(n) {
  const raw = n?.appointmentEndAt || n?.appointmentStartAt
  if (!raw) return false
  const ts = new Date(String(raw).replace(/-/g, '/')).getTime()
  return Number.isFinite(ts) && ts < Date.now()
}

async function loadNotices() {
  noticesLoading.value = true
  try {
    const res = await listInterviewerNotices()
    notices.value = res.data || []
  } catch (e) {
    notices.value = []
  } finally {
    noticesLoading.value = false
  }
}
loadNotices()

async function respondNotice(n, accept) {
  try {
    const res = await respondInterviewNotice(n.sessionId, accept)
    // 与本人已确认的其他面试时间冲突：不写入接受状态，由面试官决定是否通知主面试官
    if(accept && res.data?.conflict){
      const list = (res.data.conflicts || []).map(c => `${c.positionTitle}（${c.startTime}-${c.endTime}）`).join('\n')
      try{
        await ElMessageBox.confirm(
          `接受该邀约与您已确认的面试时间冲突：\n${list}\n\n是否通知主面试官改期或更换面试官？`,
          '时间冲突',
          { confirmButtonText: '通知主面试官', cancelButtonText: '暂不通知', type: 'warning' }
        )
        const notified = await notifyPrimaryConflict(n.sessionId, '')
        ElMessage.success(notified.data?.message || '已通知主面试官')
      }catch(e){ /* 选择暂不通知 */ }
      return
    }
    ElMessage.success(accept ? '已接受面试邀约' : '已拒绝面试邀约')
    await loadNotices()
  } catch (e) {
    ElMessage.error(e?.message || '操作失败')
  }
}

// 接受邀约后可进入等候室（与链接进入一致，走会前准备页）
function enterWaitingRoom(n) {
  router.push({ path: '/enterprise/conference/prep', query: { sessionId: n.sessionId } })
}

async function loadConversations() {
  try {
    const res = await listSessions()
    conversations.value = (res.data || []).map(s => ({
      id: s.sessionId,
      peerId: s.peerId,
      name: s.peerName || ('用户' + s.peerId),
      avatar: resolveUrl(s.peerAvatar),
      summary: s.lastMessage || '',
      time: fmtTime(s.lastMessageAt),
      unread: s.unread || 0
    }))
  } catch (e) {
    ElMessage.error(e?.message || '加载会话失败')
  }
}

async function openConv(c) {
  newChat.value = null
  activeId.value = c.id
  peerPositions.value = []
  peerPositionsReady.value = false
  aiSuggestions.value = []
  if (c.system) {
    await loadNotices()
    return
  }
  c.unread = 0
  loading.value = true
  loadPeerPositions()
  try {
    await loadMessages(c.id)
    scrollToBottom()
    await readSession(c.id)
    refreshUnread()
  } catch (e) {
    ElMessage.error(e?.message || '加载消息失败')
  } finally {
    loading.value = false
  }
}

async function loadMessages(sessionId) {
  const res = await listMessages(sessionId)
  messages.value = (res.data || []).map(m => ({
    id: m.messageId,
    mine: !!m.isMine,
    type: m.type,
    text: m.content,
    // 岗位卡片解析失败时保留原文气泡，避免消息丢失
    job: m.type === 6 ? parseJobCard(m.content) : null,
    call: m.type === 6 ? parseCallCard(m.content) : null,
    card: parseInterviewCard(m.content),
    invite: m.type === 1 ? parseInvite(m.content) : null,
    exam: parseExam(m.content),
    attachmentUrl: attachmentUrl(m.attachmentUrl),
    time: fmtTime(m.sendTime)
  }))
  fillInviteTimes()
  hydrateExamStatus()
}

// 历史邀请消息正文没有预约时间：按链接令牌补全卡片上的面试时间
const inviteTimeCache = new Map()
async function fillInviteTimes() {
  const grouped = new Map()
  for (const m of messages.value) {
    const inv = m.invite
    if (!inv || inv.time || !inv.link) continue
    const token = inv.link.match(/[?&]token=([A-Za-z0-9_-]+)/)?.[1]
    if (!token) continue
    if (!grouped.has(token)) grouped.set(token, [])
    grouped.get(token).push(inv)
  }
  await Promise.all([...grouped].map(async ([token, invites]) => {
    if (!inviteTimeCache.has(token)) {
      let time = ''
      try {
        const d = (await verifyRoomToken(token)).data || {}
        if (d.appointmentStartAt) {
          time = d.appointmentStartAt + (d.appointmentEndAt ? ' ~ ' + d.appointmentEndAt : '')
        }
      } catch (e) { /* 令牌无效则不显示时间 */ }
      inviteTimeCache.set(token, time)
    }
    const time = inviteTimeCache.get(token)
    if (time) invites.forEach(inv => { inv.time = time })
  }))
}

// 候选人页"发起对话"进入：已有会话直接打开，否则进入新会话态（空聊天框）
function startChatWith(peerId, peerName) {
  const existing = conversations.value.find(c => String(c.peerId) === String(peerId))
  if (existing) { openConv(existing); return }
  activeId.value = null
  messages.value = []
  newChat.value = { peerId, peerName }
  loadPeerPositions()
  scrollToBottom()
}

async function send() {
  const text = input.value.trim()
  if (!text || !activeConv.value) return
  try {
    const body = { type: 1, content: text }
    if (activeId.value != null) body.sessionId = activeId.value
    else body.peerId = newChat.value.peerId
    await sendMessage(body)
    input.value = ''
    emojiOpen.value = false
    await afterSend()
  } catch (e) {
    ElMessage.error(e?.message || '发送失败')
  }
}

async function pickFile() { fileInput.value?.click() }

function pickImage() { imageInput.value?.click() }

async function onFileChange(e) {
  const file = e.target.files?.[0]
  e.target.value = ''
  await sendAttachment(file)
}

async function onImageChange(e) {
  const file = e.target.files?.[0]
  e.target.value = ''
  await sendAttachment(file)
}

// 图片按 type=2 发送（气泡内直接预览），其他文件按 type=3 发送
async function sendAttachment(file) {
  if (!file || !activeConv.value) return
  try {
    const fd = new FormData()
    fd.append('file', file)
    const up = await uploadAttachment(fd)
    const body = {
      type: /^image\//i.test(file.type || '') ? 2 : 3,
      content: up.originalFilename || file.name,
      attachmentUrl: up.fileName
    }
    if (activeId.value != null) body.sessionId = activeId.value
    else body.peerId = newChat.value.peerId
    await sendMessage(body)
    await afterSend()
  } catch (err) {
    ElMessage.error(err?.message || '附件发送失败')
  }
}

// 发送后刷新：新会话态下激活后端创建的会话，否则重拉当前会话消息
async function afterSend() {
  if (activeId.value == null && newChat.value) {
    await loadConversations()
    const created = conversations.value.find(c => String(c.peerId) === String(newChat.value.peerId))
    if (created) { activeId.value = created.id; newChat.value = null; created.unread = 0; await loadMessages(created.id) }
  } else {
    await loadMessages(activeId.value)
    await loadConversations()
  }
  scrollToBottom()
  refreshUnread()
}

function addEmoji(e) { input.value += e; inputEl.value?.focus() }

function useTemplate(text) {
  input.value = text
  nextTick(() => { inputEl.value?.focus(); inputEl.value?.setSelectionRange(text.length, text.length) })
}

async function markRead() {
  conversations.value.forEach(c => { c.unread = 0 })
  await readAll()
  refreshUnread()
}

// 跳转录制回放页，按当前会话对方（候选人）查看其全部面试录制
function openRecordings() {
  const peer = peerUserId.value
  if (peer == null) { ElMessage.warning('当前会话缺少对方信息，无法查看录制'); return }
  router.push({
    path: '/enterprise/conference/records',
    query: { candidateUserId: peer, candidateName: activeConv.value?.name || '' }
  })
}

// ---------- 发送笔试：选择笔试阶段与试卷，设置考试开放时间与双机位要求 ----------
const examOpen = ref(false)
const examLoading = ref(false)
const examSending = ref(false)
const examPapers = ref([])
const examMinStart = ref('')
const examForm = ref({ positionId: null, stageId: null, paperKey: null, startAt: '', endAt: '', maxAttempts: 1, passThreshold: 60, forceDualCamera: 0, dualAngle: '侧后方 45°，须拍到桌面与双手', dualNote: '' })
// 可发送笔试的岗位（只保留有启用试卷的投递岗位）
const examPositions = computed(() => {
  const map = new Map()
  for (const p of examPapers.value) {
    if (!map.has(p.positionId)) map.set(p.positionId, { positionId: p.positionId, positionTitle: p.positionTitle, count: 0 })
    map.get(p.positionId).count++
  }
  return [...map.values()]
})
const examPositionPapers = computed(() => examPapers.value.filter(p => p.positionId === examForm.value.positionId))
const selectedExamPaper = computed(() => examPapers.value.find(p => p.key === examForm.value.paperKey) || null)
// 当前笔试卷所属投递在流程中的笔试阶段（已通过的轮次已由后端剔除）
const examPosition = computed(() => (peerPositions.value || [])
  .find(p => Number(p.positionId) === Number(examForm.value.positionId)) || null)
const examStages = computed(() => ((examPosition.value || {}).stages || [])
  .filter(s => Number(s.type) === 1))
const currentExamStage = computed(() => examStages.value
  .find(s => Number(s.stageId) === Number(examForm.value.stageId)) || null)

function pad2(n) { return String(n).padStart(2, '0') }
function addDays(time, days) {
  const d = new Date(String(time).replace(/-/g, '/').replace('T', ' '))
  d.setDate(d.getDate() + days)
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}T${pad2(d.getHours())}:${pad2(d.getMinutes())}`
}
function toTs(v) {
  if (!v) return null
  const t = new Date(String(v).replace(/-/g, '/').replace('T', ' ')).getTime()
  return isNaN(t) ? null : t
}

function onExamPositionChange() {
  const first = examPositionPapers.value[0]
  examForm.value.paperKey = first ? first.key : null
  applyExamStageDefault()
}

// 与「笔试面试安排中心」一致：定位到候选人当前所在的笔试阶段，只有一个笔试阶段时自动选中
function applyExamStageDefault() {
  const stages = examStages.value
  if (!stages.length) { examForm.value.stageId = null; return }
  const cur = examPosition.value?.currentStageId
  const matched = stages.find(s => Number(s.stageId) === Number(cur))
  examForm.value.stageId = (stages.length === 1 ? stages[0] : matched || null)?.stageId ?? null
}

async function openExamModal() {
  const peer = peerUserId.value
  if (peer == null) { ElMessage.warning('当前会话缺少对方信息，无法发送笔试'); return }
  examPapers.value = []
  const start = defaultStartTime()
  examMinStart.value = start
  examForm.value = { positionId: null, stageId: null, paperKey: null, startAt: start, endAt: addDays(start, 7), maxAttempts: 1, passThreshold: 60, forceDualCamera: 0, dualAngle: '侧后方 45°，须拍到桌面与双手', dualNote: '' }
  examOpen.value = true
  examLoading.value = true
  try {
    if (!peerPositionsReady.value) await loadPeerPositions()
    const papers = []
    for (const pos of peerPositions.value || []) {
      const res = await listPapers(pos.positionId).catch(() => null)
      for (const p of res?.data || []) {
        if (Number(p.status) !== 1) continue
        papers.push({
          ...p,
          positionId: pos.positionId,
          positionTitle: pos.positionTitle || p.positionTitle,
          key: `${pos.positionId}-${p.paperId}`
        })
      }
    }
    examPapers.value = papers
    if (papers.length) {
      examForm.value.positionId = papers[0].positionId
      examForm.value.paperKey = papers[0].key
      applyExamStageDefault()
    }
  } finally {
    examLoading.value = false
  }
}

async function sendExamToChat() {
  const peer = peerUserId.value
  const paper = selectedExamPaper.value
  if (peer == null || !paper) { ElMessage.warning('请选择要发送的试卷'); return }
  if (!candidateBase) { ElMessage.error('未配置候选人端地址，无法生成完整链接'); return }
  if (!examStages.value.length) { ElMessage.warning('该岗位当前没有待考的笔试阶段（可能已通过笔试或流程未配置）'); return }
  if (!examForm.value.stageId) { ElMessage.warning('请选择该岗位流程中的具体笔试阶段'); return }
  const candidateId = Number(examPosition.value?.candidateId)
  if (!candidateId) { ElMessage.warning('未取到候选人的投递信息，请刷新会话后重试'); return }
  if (!examForm.value.startAt || !examForm.value.endAt) { ElMessage.warning('请设置考试开始和结束时间'); return }
  const startAt = String(examForm.value.startAt).replace('T', ' ')
  const endAt = String(examForm.value.endAt).replace('T', ' ')
  if (toTs(endAt) <= toTs(startAt)) { ElMessage.warning('考试结束时间必须晚于开始时间'); return }
  const windowMin = (toTs(endAt) - toTs(startAt)) / 60000
  if (Number(paper.durationMin) && windowMin < Number(paper.durationMin)) {
    ElMessage.warning(`考试开放时间需覆盖试卷时长（${paper.durationMin} 分钟）`); return
  }
  // 与安排中心一致：从现在到结束必须还能完整考完一份试卷
  if (Number(paper.durationMin) && (toTs(endAt) - Date.now()) / 60000 < Number(paper.durationMin)) {
    ElMessage.warning(`距考试结束不足一份试卷时长（${paper.durationMin} 分钟），请延长结束时间`); return
  }
  const stageId = Number(examForm.value.stageId)
  examSending.value = true
  try {
    let scheduleId = null
    const dual = Number(examForm.value.forceDualCamera) ? 1 : 0
    const sres = await listSchedules({ positionId: paper.positionId, pageNum: 1, pageSize: 50 }).catch(() => null)
    // 仅复用笔试阶段、试卷、开放时间与双机位设置完全一致的进行中安排；设置不同则新建
    const hit = (sres?.rows || []).find(s => {
      if (Number(s.stageId) !== stageId) return false
      if (Number(s.paperId) !== Number(paper.paperId)) return false
      if (Number(s.status) >= 2) return false
      return toTs(s.startAt) === toTs(startAt) && toTs(s.endAt) === toTs(endAt)
        && Number(s.forceDualCamera || 0) === dual
    })
    if (hit) {
      scheduleId = hit.scheduleId
    } else {
      const payload = schedulePayload({
        ...examForm.value,
        paperId: paper.paperId,
        maxAttempts: 1,
        passThreshold: Math.min(Number(examForm.value.passThreshold) || 60, Number(paper.totalScore) || 60),
        autoInterviewerId: ''
      }, { positionId: paper.positionId, stageId })
      const res = await createSchedule(payload)
      scheduleId = res?.data
    }
    if (!scheduleId) throw new Error('创建考试安排失败')
    // 与安排中心一致：把候选人加入该场次的参考名单，否则候选人端链接打不开
    const assignRes = await assignExamCandidates(scheduleId, { candidateIds: [candidateId], source: 'message_center' })
    const rejected = assignRes?.data?.rejected || []
    if (rejected.length) {
      ElMessage.warning(rejected[0].reason || '候选人无法加入该笔试场次，请确认其流程阶段')
      return
    }
    const url = `${candidateBase}/agent/exam?scheduleId=${scheduleId}`
    const dualText = dual ? '本次考试强制开启双机位监考。' : ''
    const stageText = currentExamStage.value?.name ? `阶段「${currentExamStage.value.name}」，` : ''
    const body = {
      type: 1,
      content: `【在线笔试】${paper.positionTitle || '应聘岗位'}《${paper.name}》，${stageText}考试开放时间 ${startAt} 至 ${endAt}（试卷时长 ${paper.durationMin} 分钟）。${dualText}请点击链接进入笔试作答：${url}`
    }
    if (activeId.value != null) body.sessionId = activeId.value
    else body.peerId = newChat.value.peerId
    await sendMessage(body)
    examOpen.value = false
    await afterSend()
    ElMessage.success('笔试链接已发送，候选人已加入考试名单')
  } catch (e) {
    ElMessage.error(e?.message || '发送笔试失败')
  } finally {
    examSending.value = false
  }
}

// ---------- 发起视频面试：生成会议链接 ----------
const linkOpen = ref(false)
const positionsLoading = ref(false)
const generating = ref(false)
const positions = ref([])
const interviewers = ref([])
const selectedInterviewerIds = ref([])
const linkResult = ref(null)
const linkForm = ref({ peerUserId: null, positionId: null, stageId: null, startTime: '', durationMinutes: 45, mode: 2 })
// 面试开始时间默认取最近的 5 分钟整点，面试安排按该时间排序
function defaultStartTime() {
  const d = new Date(Date.now() + 5 * 60 * 1000)
  d.setMinutes(d.getMinutes() - d.getMinutes() % 5, 0, 0)
  const pad = (n) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`
}
const minStartTime = ref('')
// 生成链接时锁定的阶段名，随邀请文案一起发送
const generatedStageName = ref('')
// 会话对方在各岗位流程中的当前阶段（聊天头部展示）
const peerPositions = ref([])

// 流程阶段类型：1-在线笔试 2-AI技术面试 3-HR综合面试 4-编程实操
const STAGE_TYPE_LABEL = { 1: '在线笔试', 2: 'AI 技术面试', 3: 'HR 综合面试', 4: '编程实操' }
// 阶段类型 → 默认面试方式：AI技术面试默认 AI+单面试官，HR综合面试默认 无AI纯人工，编程实操默认 纯AI
const STAGE_TYPE_MODE = { 2: 2, 3: 4, 4: 1 }
// 当前所选岗位可用的面试阶段（笔试不参与视频面试，直接过滤）
const currentStages = computed(() => ((positions.value.find(p => p.positionId === linkForm.value.positionId) || {}).stages || [])
  .filter(s => Number(s.type) !== 1))
const currentStage = computed(() => currentStages.value.find(s => s.stageId === linkForm.value.stageId) || null)
const peerPositionsReady = ref(false)
const peerStageText = computed(() => {
  if (!peerPositionsReady.value) return ''
  if (!peerPositions.value.length) return '暂未投递简历'
  return peerPositions.value
    .map(p => `${p.positionTitle || '未命名岗位'} · ${p.currentStageName || '未进入流程'}`)
    .join(' / ')
})


// 面试模式与面试官人数严格联动
const MODE_HINT = { 1: '纯AI 无需面试官，本企业成员可凭链接旁听', 2: '需选择 1 位面试官', 3: '需选择至少 2 位面试官', 4: '需选择至少 1 位面试官' }
// 发送链接时固定写明面试方式，候选人端据此进入对应流程
const MODE_LABEL = { 1: '纯AI面试', 2: 'AI+单面试官', 3: 'AI+多面试官', 4: '无AI纯人工' }
const needInterviewers = computed(() => linkForm.value.mode !== 1)

// 当前会话对方用户 ID（新会话态取 newChat）
const peerUserId = computed(() => activeConv.value?.peerId ?? newChat.value?.peerId ?? null)
// 候选人端地址：优先用构建配置，未配置时按当前访问地址同源 + /user 运行时拼接
const candidateBase = candidateAppBase()
// 链接拼接规则：候选人端统一入口页 + token（权威定义，不带其它参数）
const linkUrl = computed(() => (linkResult.value ? candidateBase + '/conference-join?token=' + linkResult.value.token : ''))
// 只有带协议头的绝对地址才能直接点击进入，相对地址一律视为不完整
const linkComplete = computed(() => /^https?:\/\//.test(linkUrl.value))

function openLinkModal() {
  const peer = peerUserId.value
  if (peer == null) { ElMessage.warning('当前会话缺少对方信息，无法发起视频面试'); return }
  linkForm.value = { peerUserId: peer, positionId: null, stageId: null, startTime: defaultStartTime(), durationMinutes: 45, mode: 2 }
  minStartTime.value = defaultStartTime()
  generatedStageName.value = ''
  positions.value = []
  selectedInterviewerIds.value = []
  linkResult.value = null
  linkOpen.value = true
  loadPositions()
  loadInterviewers()
}

async function loadInterviewers() {
  try {
    const res = await listInterviewers()
    interviewers.value = res.data || []
  } catch (e) {
    interviewers.value = []
  }
}

function toggleInterviewer(id) {
  const list = selectedInterviewerIds.value
  const idx = list.indexOf(id)
  // 单面试官模式为单选，多面试官 / 纯人工可多选
  if (linkForm.value.mode === 2) {
    selectedInterviewerIds.value = idx >= 0 ? [] : [id]
    return
  }
  if (idx >= 0) list.splice(idx, 1)
  else list.push(id)
}

function validateMode() {
  const mode = linkForm.value.mode
  const count = selectedInterviewerIds.value.length
  if (mode === 1 && count > 0) { ElMessage.warning('纯AI面试无需选择面试官'); return false }
  if (mode === 2 && count !== 1) { ElMessage.warning('AI + 单面试官模式需选择 1 位面试官'); return false }
  if (mode === 3 && count < 2) { ElMessage.warning('AI + 多面试官模式需选择至少 2 位面试官'); return false }
  if (mode === 4 && count < 1) { ElMessage.warning('无AI纯人工模式需选择至少 1 位面试官'); return false }
  return true
}

// 切换模式时收敛已选面试官，避免残留不符合人数要求的选择
function onModeChange() {
  if (linkForm.value.mode === 1) selectedInterviewerIds.value = []
  else if (linkForm.value.mode === 2 && selectedInterviewerIds.value.length > 1) {
    selectedInterviewerIds.value = selectedInterviewerIds.value.slice(0, 1)
  }
}

async function loadPositions() {
  positionsLoading.value = true
  try {
    const res = await listCandidatePositions(linkForm.value.peerUserId)
    positions.value = res.data || []
    if (positions.value.length) {
      linkForm.value.positionId = positions.value[0].positionId
      onPositionChange()
    }
  } catch (e) {
    positions.value = []
    ElMessage.error(e?.message || '加载候选人岗位失败')
  } finally {
    positionsLoading.value = false
  }
}

// 切换岗位：优先定位候选人当前阶段（笔试阶段不参与视频面试）
function onPositionChange() {
  const pos = positions.value.find(p => p.positionId === linkForm.value.positionId) || {}
  const stages = (pos.stages || []).filter(s => Number(s.type) !== 1)
  const matched = stages.find(s => s.stageId === pos.currentStageId)
  linkForm.value.stageId = matched ? matched.stageId : (stages[0]?.stageId ?? null)
  applyStageDefaults()
}

// 按阶段类型带出默认面试方式，时长取流程模板中该阶段配置
function applyStageDefaults() {
  const stage = currentStage.value
  if (!stage) return
  if (stage.duration) linkForm.value.durationMinutes = Number(stage.duration)
  const mode = STAGE_TYPE_MODE[Number(stage.type)]
  if (mode) linkForm.value.mode = mode
  onModeChange()
}

function stageLabel(stage) {
  const type = STAGE_TYPE_LABEL[Number(stage.type)] || '面试'
  return stage.duration ? `${stage.name}（${type} · ${stage.duration}分钟）` : `${stage.name}（${type}）`
}

// 聊天头部展示会话对方全部投递岗位的当前阶段
async function loadPeerPositions() {
  const peer = peerUserId.value
  peerPositionsReady.value = false
  if (peer == null) { peerPositions.value = []; return }
  try {
    const res = await listCandidatePositions(peer)
    peerPositions.value = res.data || []
  } catch (e) {
    peerPositions.value = []
  } finally {
    peerPositionsReady.value = true
  }
}

async function generateLink() {
  if (linkForm.value.positionId == null) { ElMessage.warning('请选择面试岗位'); return }
  if (!linkForm.value.startTime) { ElMessage.warning('请选择面试开始时间'); return }
  if (new Date(linkForm.value.startTime).getTime() < Date.now()) { ElMessage.warning('面试开始时间不能早于当前时间'); return }
  if (!validateMode()) return
  generating.value = true
  generatedStageName.value = currentStage.value?.name || ''
  try {
    const res = await createRoomLink({
      peerUserId: linkForm.value.peerUserId,
      positionId: linkForm.value.positionId,
      // 阶段随场次落库，面试安排/流程流转才能读到轮次
      stageId: linkForm.value.stageId,
      // 预约开始时间随场次落库，面试安排按该时间排序
      startTime: linkForm.value.startTime.replace('T', ' '),
      durationMinutes: linkForm.value.durationMinutes,
      mode: linkForm.value.mode,
      interviewerIds: selectedInterviewerIds.value
    })
    linkResult.value = res.data || null
  } catch (e) {
    ElMessage.error(e?.message || '生成链接失败')
  } finally {
    generating.value = false
  }
}

async function copyLink() {
  if (!linkUrl.value) return
  try {
    await navigator.clipboard.writeText(linkUrl.value)
    ElMessage.success('链接已复制')
  } catch (e) {
    ElMessage.warning('复制失败，请手动选择链接复制')
  }
}

async function sendLinkToChat() {
  if (!linkResult.value) return
  if (!linkComplete.value) {
    ElMessage.error('未配置候选人端地址，链接不完整无法发送，请在 .env 中设置 VITE_CANDIDATE_APP_URL')
    return
  }
  try {
    const company = linkResult.value.companyName || '公司'
    const position = linkResult.value.positionTitle || '岗位'
    const mode = Number(linkResult.value.mode ?? linkForm.value.mode)
    const modeLabel = MODE_LABEL[mode] || '视频面试'
    const stage = cleanInterviewTag(generatedStageName.value)
    const inviteTag = mode === 4
      ? `·${stage || '面试'}`
      : stage ? `·${stage}·${modeLabel}` : `·${modeLabel}`
    // 带上预约起止时间，便于 HR 与候选人在会话中直接核对
    const startAt = linkResult.value.appointmentStartAt || String(linkForm.value.startTime || '').replace('T', ' ')
    const endAt = linkResult.value.appointmentEndAt || ''
    const timePart = startAt ? `面试时间：${startAt}${endAt ? ' ~ ' + endAt : ''} ` : ''
    // 以普通文本消息发送（type=1），与日常聊天一致，链接在气泡内可点击
    const body = { type: 1, content: `【面试邀请${inviteTag}】${company} ${position} ${timePart}视频面试，请点击链接进入：${linkUrl.value}` }
    if (activeId.value != null) body.sessionId = activeId.value
    else body.peerId = newChat.value.peerId
    await sendMessage(body)
    linkOpen.value = false
    await afterSend()
    ElMessage.success('已发送到会话')
  } catch (e) {
    ElMessage.error(e?.message || '发送失败')
  }
}

// ---------- 发送调研问卷：选择问卷模板，生成匿名填写链接并发送到会话 ----------
const surveyOpen = ref(false)
const surveyTemplates = ref([])
const surveyLoading = ref(false)
const surveySending = ref(false)
const selectedSurveyId = ref(null)
const surveyLink = ref('')
const SURVEY_SCENE = { 1: '面试后', 2: '初筛后', 3: '录用后', 4: '淘汰后', 5: '投递简历后' }
function sceneText(v) { return SURVEY_SCENE[Number(v)] || '—' }

async function openSurveyModal() {
  const peer = peerUserId.value
  if (peer == null) { ElMessage.warning('当前会话缺少对方信息，无法发送调研问卷'); return }
  selectedSurveyId.value = null
  surveyLink.value = ''
  surveyOpen.value = true
  surveyLoading.value = true
  try {
    const res = await listSurveyTemplates()
    surveyTemplates.value = res.data || []
  } catch (e) {
    surveyTemplates.value = []
    ElMessage.error(e?.message || '加载问卷模板失败')
  } finally {
    surveyLoading.value = false
  }
}

// 链接拼接规则：候选人端统一入口页 + 匿名令牌
function surveyLinkUrl(token) {
  return candidateBase + '/survey-fill?token=' + token
}

async function sendSurveyToChat() {
  const peer = peerUserId.value
  if (peer == null || selectedSurveyId.value == null) { ElMessage.warning('请选择要发送的调研问卷'); return }
  surveySending.value = true
  try {
    const res = await sendSurvey({ candidateUserId: peer, templateId: selectedSurveyId.value })
    const info = res.data || {}
    surveyLink.value = surveyLinkUrl(info.token)
    const tplName = info.templateName || '调研问卷'
    // 以普通文本消息发送（type=1），与日常聊天一致，链接在气泡内可点击
    const body = { type: 1, content: `【满意度调研】诚邀您填写《${tplName}》：${surveyLink.value}` }
    if (activeId.value != null) body.sessionId = activeId.value
    else body.peerId = newChat.value.peerId
    await sendMessage(body)
    surveyOpen.value = false
    await afterSend()
    ElMessage.success('调研问卷已发送')
  } catch (e) {
    ElMessage.error(e?.message || '发送失败')
  } finally {
    surveySending.value = false
  }
}

let examPollTimer = null
onMounted(async () => {
  await loadConversations()
  const { peerId, peerName, notices } = route.query
  if (peerId) {
    startChatWith(peerId, peerName || ('用户' + peerId))
  } else if (notices) {
    openConv(noticeConv.value)
  } else if (conversations.value.length) {
    openConv(conversations.value[0])
  } else {
    openConv(noticeConv.value)
  }
  refreshUnread()
  // 只定时刷新未读角标，不再重载会话与消息列表，避免页面反复刷新
  refreshTimer = window.setInterval(refreshUnread, 30000)
  // 笔试卡片状态轮询刷新，保证「待开始 → 笔试中」及时反映
  examPollTimer = window.setInterval(() => {
    if (messages.value.some(m => m.exam)) hydrateExamStatus()
  }, 10000)
})

// 已在消息页时再次使用顶栏搜索，同步关键词筛选会话
watch(() => route.query.keyword, kw => {
  if (typeof kw === 'string') keyword.value = kw
})

onBeforeUnmount(() => {
  if (refreshTimer) window.clearInterval(refreshTimer)
  if (examPollTimer) window.clearInterval(examPollTimer)
})
</script>

<template>
  <div class="messages-page">
    <aside class="conversation-panel">
      <div class="search-row">
        <label class="conversation-search"><Search :size="16"/><input v-model="keyword" placeholder="搜索会话、姓名（支持拼音/首字母）"/></label>
        <button class="read-all" :disabled="!totalUnread" title="全部已读" @click="markRead"><Bell :size="15"/></button>
      </div>
      <div class="conversation-list">
        <article v-for="item in filtered" :key="item.id" :class="{active:activeId===item.id}" @click="openConv(item)">
          <MiniAvatar :name="item.name" :size="40" color="#356f65" :src="item.avatar"/>
          <div><h3>{{item.name}}</h3><p v-if="!item.system">{{item.summary || '暂无消息'}}</p></div><time v-if="!item.system">{{item.time}}</time><em v-if="item.unread">{{item.unread}}</em>
        </article>
        <p v-if="!filtered.length" class="empty-list">没有匹配的会话</p>
      </div>
    </aside>

    <section class="chat-panel">
      <template v-if="activeConv">
        <header class="chat-head">
          <MiniAvatar :name="activeConv.name" :size="40" color="#356f65" :src="activeConv.avatar"/>
          <div class="chat-head-info"><h2>{{activeConv.name}}<em v-if="peerStageText" class="peer-stage" :title="peerStageText">{{ peerStageText }}</em></h2><p>{{activeConv.summary}}</p></div>
          <button v-if="!activeConv.system" class="btn primary" @click="openLinkModal"><Video :size="16"/>发起视频面试</button>
        </header>
        <div v-if="activeConv.system" class="notice-stream">
          <p v-if="noticesLoading" class="stream-loading">加载中…</p>
          <p v-else-if="!notices.length" class="stream-loading">暂无面试预约通知</p>
          <article v-for="n in notices" :key="n.sessionId" class="notice-card">
            <header class="nc-head">
              <span class="nc-badge" :class="'st'+Number(n.acceptStatus)">{{ noticeStatusText(n.acceptStatus) }}</span>
              <em v-if="Number(n.isPrimary)===1" class="nc-primary">主面试官</em>
              <time>{{ n.noticeAt }}</time>
            </header>
            <h3>{{ n.candidateName }} · {{ n.positionTitle }}</h3>
            <p class="nc-line">面试方式：{{ NOTICE_MODE_LABEL[n.mode] || '—' }}</p>
            <p class="nc-line">预约时间：{{ n.appointmentStartAt }} ~ {{ n.appointmentEndAt }}</p>
            <div class="nc-actions">
              <template v-if="Number(n.acceptStatus)===0">
                <span v-if="noticeExpired(n)" class="nc-expired">面试时间已过，您尚未确认是否参加本次面试</span>
                <template v-else>
                  <button class="nc-accept" @click="respondNotice(n, true)">接受担任本次面试</button>
                  <button class="nc-reject" @click="respondNotice(n, false)">拒绝</button>
                </template>
              </template>
              <button v-else-if="Number(n.acceptStatus)===1" class="nc-enter" @click="enterWaitingRoom(n)">进入等候室</button>
              <span v-else class="nc-rejected">已拒绝本次面试</span>
            </div>
          </article>
        </div>
        <div v-else ref="scroller" class="message-stream">
          <div v-for="msg in messages" :key="msg.id" :class="['message-row', (msg.card || msg.exam || msg.call) ? (msg.mine ? 'me' : 'other') : (msg.type===5?'system':(msg.mine?'me':'other'))]">
            <template v-if="msg.card">
              <article class="reschedule-bubble">
                <div class="ib-head">
                  <CalendarClock :size="16"/><span>面试改期</span>
                  <em v-if="msg.card.status" :class="['rb-status', msg.card.statusKey]">{{ msg.card.status }}</em>
                </div>
                <p class="rb-line"><span>候选人</span><b>{{ msg.card.candidate || '—' }}</b></p>
                <p class="rb-line"><span>应聘岗位</span><b>{{ msg.card.position || '—' }}</b></p>
                <p v-if="msg.card.originalStartTime" class="rb-line"><span>原面试时间</span><b>{{ msg.card.originalStartTime }}</b></p>
                <p v-if="msg.card.newTime" class="rb-line"><span>申请改期至</span><b>{{ msg.card.newTime }}</b></p>
                <p v-if="msg.card.reason" class="rb-line"><span>改期原因</span><b>{{ msg.card.reason }}</b></p>
                <p v-if="msg.card.reviewNote" class="rb-memo">{{ msg.card.reviewNote }}</p>
              </article>
              <time v-if="msg.time">{{msg.time}}</time>
            </template>
            <template v-else-if="msg.type===5 && !msg.exam"><span class="system-line">{{msg.text}}</span></template>
            <template v-else-if="msg.type===3">
              <a class="bubble file-bubble" :href="msg.attachmentUrl" target="_blank" download><FileText :size="14"/><b>{{msg.text}}</b><small>查看</small></a>
              <time v-if="msg.time">{{msg.time}}</time>
            </template>
            <template v-else-if="msg.type===2">
              <a v-if="msg.attachmentUrl && !msg.broken" class="bubble img-bubble" :href="msg.attachmentUrl" target="_blank"><img :src="msg.attachmentUrl" :alt="msg.text" @error="msg.broken = true"/></a>
              <span v-else class="bubble img-bubble img-broken">图片无法加载（{{msg.text}}）</span>
              <time v-if="msg.time">{{msg.time}}</time>
            </template>
            <template v-else-if="msg.invite">
              <article class="invite-bubble">
                <div class="ib-head"><Video :size="16"/><span>面试邀请</span></div>
                <div v-if="msg.invite.tags.length" class="ib-tags"><span v-for="t in msg.invite.tags" :key="t">{{ t }}</span></div>
                <p v-if="msg.invite.time" class="ib-time"><Clock3 :size="13"/>{{ msg.invite.time }}</p>
                <p class="ib-desc">{{ msg.invite.desc }}</p>
                <a v-if="msg.invite.link" class="ib-link" :href="msg.invite.link" target="_blank" rel="noopener noreferrer"><Video :size="14"/>进入面试间</a>
              </article>
              <time v-if="msg.time">{{msg.time}}</time>
            </template>
            <template v-else-if="msg.exam">
              <article class="reschedule-bubble">
                <div class="ib-head">
                  <FileText :size="16"/><span>在线笔试</span>
                  <em :class="['rb-status', examStatusOf(msg).key]">{{ examStatusOf(msg).text }}</em>
                </div>
                <p class="rb-line"><span>应聘岗位</span><b>{{ examView(msg).position || '—' }}</b></p>
                <p class="rb-line"><span>考试试卷</span><b>{{ examView(msg).paper || '—' }}</b></p>
                <p v-if="examView(msg).timeRange" class="rb-line"><span>开放时间</span><b>{{ examView(msg).timeRange }}</b></p>
                <p v-if="examView(msg).duration" class="rb-line"><span>试卷时长</span><b>{{ examView(msg).duration }} 分钟</b></p>
                <button v-if="examStatusOf(msg).key === 'ongoing'" class="ex-enter" @click="enterExamMonitor(msg)"><ShieldCheck :size="13"/>进入监考</button>
              </article>
              <time v-if="msg.time">{{msg.time}}</time>
            </template>
            <template v-else-if="msg.call">
              <article class="reschedule-bubble call-bubble">
                <div class="ib-head">
                  <Video v-if="msg.call.video" :size="16"/><Play v-else :size="16"/>
                  <span>{{ msg.call.mediaText }}</span>
                  <em :class="['rb-status', msg.call.statusKey]">{{ msg.call.statusText }}</em>
                </div>
                <p class="rb-line"><span>通话时长</span><b>{{ msg.call.durationText || '未接通' }}</b></p>
                <p v-if="msg.call.startedAt" class="rb-line"><span>开始时间</span><b>{{ msg.call.startedAt }}</b></p>
                <p v-if="msg.call.endedAt" class="rb-line"><span>结束时间</span><b>{{ msg.call.endedAt }}</b></p>
                <p v-if="!msg.call.connected" class="rb-memo">本次通话未接通，没有建立音视频连接。</p>
              </article>
              <time v-if="msg.time">{{msg.time}}</time>
            </template>
            <template v-else-if="msg.job">
              <article class="job-bubble" :title="'查看岗位：' + msg.job.title" @click="openJob(msg.job)">
                <h4>{{ msg.job.title }}</h4>
                <p class="jb-salary">{{ msg.job.salary }}</p>
                <p class="jb-meta">{{ msg.job.meta }}</p>
                <p class="jb-meta">{{ msg.job.company }}</p>
                <div class="jb-foot">已分享岗位 · 求职者可查看并投递</div>
              </article>
              <time v-if="msg.time">{{msg.time}}</time>
            </template>
            <template v-else>
              <span class="bubble"><template v-for="(p, i) in linkParts(msg.text)" :key="i"><a v-if="p.href" class="bubble-link" :href="p.href" target="_blank" rel="noopener noreferrer">{{ p.text }}</a><template v-else>{{ p.text }}</template></template></span>
              <time v-if="msg.time">{{msg.time}}</time>
            </template>
          </div>
          <p v-if="loading" class="stream-loading">加载中…</p>
        </div>
        <footer v-if="!activeConv.system" class="composer">
          <div class="emoji-pop" v-if="emojiOpen">
            <button v-for="e in emojis" :key="e" @click="addEmoji(e)">{{e}}</button>
          </div>
          <div class="composer-tools">
            <button title="表情" @click="emojiOpen=!emojiOpen"><Smile :size="18"/></button>
            <button title="发送图片" @click="pickImage"><Camera :size="18"/></button>
            <button title="发送文件" @click="pickFile"><Paperclip :size="18"/></button>
            <button title="发送调研文件" @click="openSurveyModal"><MessageSquareText :size="18"/></button>
            <button title="发送笔试" @click="openExamModal"><FileText :size="18"/></button>
            <button title="查看录制" @click="openRecordings"><Play :size="18"/></button>
            <button class="quick" v-if="templates.length" @click="useTemplate(templates[0].content)"><Zap :size="15"/>快捷回复</button>
            <input ref="imageInput" type="file" accept="image/*" style="display:none" @change="onImageChange" />
            <input ref="fileInput" type="file" style="display:none" @change="onFileChange" />
          </div>
          <div>
            <textarea ref="inputEl" v-model="input" rows="1" @keydown.enter.exact.prevent="send" placeholder="输入消息，Enter 发送，Shift+Enter 换行…"></textarea>
            <button class="send" @click="send"><Send :size="17"/>发送</button>
          </div>
        </footer>
      </template>
      <div v-else class="chat-empty"><p>{{ loading ? '加载中…' : '暂无会话，请在候选人详情页发起沟通' }}</p></div>
    </section>

    <aside class="template-panel"><header><span><Zap :size="17"/>快捷回复</span><small>AI 智能推荐</small></header><div class="ai-panel"><div class="ai-head"><b>AI 推荐</b><button :disabled="aiLoading" @click="generateAiReplies">{{ aiLoading ? '生成中…' : (aiSuggestions.length ? '重新生成' : '生成建议') }}</button></div><div v-if="aiLoading" class="ai-empty">正在结合会话上下文生成…</div><div v-else-if="!aiSuggestions.length" class="ai-empty">选择会话后点击生成，AI 会基于最近聊天给出 3 条话术。</div><template v-else><button v-for="(s,i) in aiSuggestions" :key="i" class="ai-item" @click="useTemplate(s)">{{ s }}</button></template></div><div class="template-list"><button v-for="item in templates" :key="item.id" @click="useTemplate(item.content)"><label>{{item.category}}</label><span>{{item.content}}</span></button></div><div class="ai-tip"><Zap :size="16"/><p><b>模板库</b>常用话术可加入下方模板库长期复用。</p></div><button class="manage" @click="openManage"><Settings2 :size="15"/>管理模板</button></aside>

    <BaseModal v-if="manageOpen" title="管理快捷回复模板" width="640px" @close="manageOpen=false">
      <div class="tpl-manage">
        <div class="tpl-form">
          <input v-model="eform.category" class="cat" placeholder="分类，如：面试安排" maxlength="30"/>
          <input v-model="eform.content" class="cnt" placeholder="回复内容" maxlength="500" @keydown.enter.prevent="submitTpl"/>
          <button class="save" @click="submitTpl">{{editing?'保存修改':'新增'}}</button>
          <button v-if="editing" class="cancel" @click="startNew()">取消编辑</button>
        </div>
        <div class="tpl-rows">
          <div v-for="t in templates" :key="t.id" class="tpl-row" :class="{on:editing===t.id}">
            <label>{{t.category}}</label>
            <span>{{t.content}}</span>
            <div class="ops"><button @click="startEdit(t)">编辑</button><button class="del" @click="removeTpl(t)">删除</button></div>
          </div>
          <p v-if="!templates.length" class="none">暂无模板，请在上方新增</p>
        </div>
      </div>
    </BaseModal>

    <BaseModal v-if="linkOpen" title="发起视频面试" width="520px" @close="linkOpen=false">
      <div class="link-form">
        <label class="lf-row">
          <span>面试岗位</span>
          <select v-model="linkForm.positionId" :disabled="!positions.length" @change="onPositionChange">
            <option v-if="!positions.length" :value="null">{{ positionsLoading ? '加载中…' : '该联系人暂无投递岗位' }}</option>
            <option v-for="p in positions" :key="p.applicationId" :value="p.positionId">{{ p.positionTitle }}</option>
          </select>
        </label>
        <label class="lf-row">
          <span>面试阶段</span>
          <select v-model="linkForm.stageId" :disabled="!currentStages.length" @change="applyStageDefaults">
            <option v-if="!currentStages.length" :value="null">该岗位未配置流程阶段</option>
            <option v-for="s in currentStages" :key="s.stageId" :value="s.stageId">{{ stageLabel(s) }}</option>
          </select>
        </label>
        <p v-if="currentStage" class="lf-stage-hint">已按阶段「{{ currentStage.name }}」带出面试方式与时长，可按实际情况调整。</p>
        <label class="lf-row">
          <span>开始时间</span>
          <input class="lf-time" type="datetime-local" v-model="linkForm.startTime" :min="minStartTime" />
        </label>
        <label class="lf-row">
          <span>面试时长</span>
          <input class="lf-num" type="number" min="15" max="180" step="5" v-model.number="linkForm.durationMinutes" />
          <em>分钟</em>
        </label>
        <label class="lf-row">
          <span>面试模式</span>
          <select v-model.number="linkForm.mode" @change="onModeChange">
            <option :value="2">AI + 单面试官</option>
            <option :value="3">AI + 多面试官</option>
            <option :value="4">无AI纯人工</option>
            <option :value="1">纯AI</option>
          </select>
        </label>
        <div class="lf-row lf-col">
          <span>面试官</span>
          <div class="lf-interviewers">
            <p class="lf-mode-hint">{{ MODE_HINT[linkForm.mode] }}</p>
            <div v-if="needInterviewers" class="lf-iv-list">
              <label v-for="iv in interviewers" :key="iv.userId" class="lf-iv" :class="{on: selectedInterviewerIds.includes(iv.userId)}">
                <input type="checkbox" :checked="selectedInterviewerIds.includes(iv.userId)" @change="toggleInterviewer(iv.userId)" />
                <b>{{ iv.userName }}</b>
                <small v-if="iv.jobTitle || iv.department">{{ iv.jobTitle || iv.department }}</small>
              </label>
              <p v-if="!interviewers.length" class="lf-iv-empty">本企业暂无可用成员</p>
            </div>
            <p v-else class="lf-iv-empty">纯AI 模式无需选择面试官</p>
          </div>
        </div>
        <button class="lf-generate" :disabled="generating || linkForm.positionId == null" @click="generateLink">
          {{ generating ? '生成中…' : '生成链接' }}
        </button>
        <div v-if="linkUrl" class="lf-result">
          <label>面试链接</label>
          <input class="lf-link" :value="linkUrl" readonly />
          <p v-if="!linkComplete" class="lf-link-warn">链接缺少候选人端域名（VITE_CANDIDATE_APP_URL 未配置），无法发送完整链接</p>
          <div class="lf-result-actions">
            <button class="lf-copy" @click="copyLink"><Copy :size="14"/>复制链接</button>
            <button class="lf-send" :disabled="!linkComplete" @click="sendLinkToChat"><Send :size="14"/>发送到会话</button>
          </div>
        </div>
      </div>
    </BaseModal>

    <BaseModal v-if="surveyOpen" title="发送调研问卷" width="480px" @close="surveyOpen=false">
      <div class="survey-form">
        <p class="sf-tip">选择要发送给「{{ activeConv?.name || '当前候选人' }}」的调研问卷，系统将生成匿名填写链接并以消息发送。</p>
        <p v-if="surveyLoading" class="sf-empty">加载中…</p>
        <p v-else-if="!surveyTemplates.length" class="sf-empty">暂无可用的调研问卷，请先在「满意度调研」中创建并启用问卷</p>
        <div v-else class="sf-list">
          <label v-for="t in surveyTemplates" :key="t.templateId" class="sf-item" :class="{ on: selectedSurveyId === t.templateId }">
            <input type="radio" :value="t.templateId" v-model="selectedSurveyId" />
            <div><b>{{ t.name }}</b><small>{{ sceneText(t.triggerScene) }} · {{ (t.questions || []).length }} 道题目</small></div>
          </label>
        </div>
        <div class="sf-foot">
          <button class="btn" @click="surveyOpen=false">取消</button>
          <button class="btn primary" :disabled="surveySending || selectedSurveyId == null" @click="sendSurveyToChat"><Send :size="14"/>{{ surveySending ? '发送中…' : '发送' }}</button>
        </div>
      </div>
    </BaseModal>

    <BaseModal v-if="examOpen" title="发送笔试" width="520px" @close="examOpen=false">
      <div class="survey-form">
        <p class="sf-tip">为「{{ activeConv?.name || '当前候选人' }}」发送岗位笔试：选择投递岗位与试卷，设置考试开放时间与双机位要求。到达结束时间仍未开考将记为缺考。</p>
        <p v-if="examLoading" class="sf-empty">加载中…</p>
        <p v-else-if="!examPapers.length" class="sf-empty">该候选人投递岗位下暂无启用试卷，请先在「在线笔试 → 试卷」中创建并启用</p>
        <template v-else>
          <label class="lf-row">
            <span>笔试岗位</span>
            <select v-model="examForm.positionId" @change="onExamPositionChange">
              <option v-for="p in examPositions" :key="p.positionId" :value="p.positionId">{{ p.positionTitle }}（{{ p.count }} 份试卷）</option>
            </select>
          </label>
          <label class="lf-row">
            <span>笔试阶段</span>
            <select v-model="examForm.stageId" :disabled="!examStages.length">
              <option v-if="!examStages.length" :value="null">该岗位流程未配置笔试阶段</option>
              <option v-for="s in examStages" :key="s.stageId" :value="s.stageId">{{ stageLabel(s) }}</option>
            </select>
          </label>
          <p v-if="!examStages.length" class="lf-link-warn">该岗位当前没有待考的笔试阶段：可能笔试已通过，或岗位流程未配置在线笔试。</p>
          <p v-else-if="examStages.length > 1" class="lf-stage-hint">该岗位有多个笔试阶段，请选择候选人当前所在的阶段；候选人未进入该阶段时无法加入考试名单。</p>
          <p v-else class="lf-stage-hint">已自动选中该岗位唯一的笔试阶段「{{ currentExamStage?.name }}」。</p>
          <div class="sf-list exam-paper-list">
            <label v-for="p in examPositionPapers" :key="p.key" class="sf-item" :class="{ on: examForm.paperKey === p.key }">
              <input type="radio" :value="p.key" v-model="examForm.paperKey" />
              <div><b>{{ p.name }}</b><small>{{ p.durationMin }} 分钟 · {{ p.totalScore }} 分</small></div>
            </label>
          </div>
          <ScheduleConfigFields :form="examForm" :min-start="examMinStart" :show-submit-rule="false" :show-auto-flow="false" />
        </template>
        <div class="sf-foot">
          <button class="btn" @click="examOpen=false">取消</button>
          <button class="btn primary" :disabled="examSending || !selectedExamPaper || !examForm.stageId" @click="sendExamToChat"><Send :size="14"/>{{ examSending ? '发送中…' : '发送' }}</button>
        </div>
      </div>
    </BaseModal>
  </div>
</template>

<style scoped>
.messages-page{height:calc(100vh - 64px);padding:24px;display:grid;grid-template-columns:292px minmax(540px,1fr) 260px;grid-template-rows:minmax(0,1fr);gap:1px;overflow:hidden}.conversation-panel,.chat-panel,.template-panel{background:white;border:1px solid #e5ebf3}.conversation-panel{border-radius:14px 0 0 14px;overflow:hidden;display:flex;flex-direction:column}.search-row{display:flex;align-items:center;gap:8px;margin:14px;flex:none}.conversation-search{height:38px;flex:1;min-width:0;display:flex;align-items:center;gap:8px;background:#f2f5f9;border-radius:9px;padding:0 11px;color:#8999af}.conversation-search input{width:100%;border:0;outline:0;background:transparent;font-size:11px}.read-all{width:38px;height:38px;flex:none;border:1px solid #e0e7f0;border-radius:9px;background:white;color:#64748b;display:grid;place-items:center;cursor:pointer}.read-all:hover:not(:disabled){border-color:#8eb2fa;color:#2563eb}.read-all:disabled{opacity:.4;cursor:not-allowed}.conversation-list{overflow:auto;flex:1}.conversation-list article{height:77px;border-top:1px solid #e8edf4;display:grid;grid-template-columns:42px 1fr auto;gap:10px;align-items:center;padding:0 14px;position:relative;cursor:pointer}.conversation-list article.active{background:#edf4ff}.conversation-list article>div{min-width:0}.conversation-list h3{font-size:12px}.conversation-list p{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;color:#7d8ca1;font-size:10px;margin-top:5px}.conversation-list time{position:absolute;right:14px;top:13px;color:#98a5b7;font-size:9px}.conversation-list em{position:absolute;right:14px;bottom:11px;width:19px;height:19px;border-radius:50%;background:#2563eb;color:white;font-style:normal;font-size:9px;display:grid;place-items:center;line-height:1}.empty-list{border-top:1px solid #e8edf4;text-align:center;color:#98a5b7;font-size:10px;padding:24px 0;margin:0}.chat-panel{display:flex;flex-direction:column;min-height:0;overflow:hidden}.chat-head{height:86px;border-bottom:1px solid #e5ebf3;display:flex;align-items:center;gap:10px;padding:0 16px;flex:none}.chat-head-info{flex:1;min-width:0}.chat-head h2{font-size:14px;display:flex;gap:6px;align-items:center}.chat-head p{display:block;color:#7c8ca3;font-size:9px;margin-top:4px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.message-stream{flex:1;overflow:auto;background:#f8fafc;padding:18px 18px 10px}.stream-loading{text-align:center;color:#98a5b7;font-size:10px}.message-row{display:flex;flex-direction:column;align-items:flex-start;margin-bottom:17px}.message-row.me{align-items:flex-end}.bubble{max-width:76%;padding:11px 13px;border-radius:5px 13px 13px 13px;background:#eaf1ff;font-size:11px;line-height:1.55;white-space:pre-wrap;word-break:break-word}.message-row.me .bubble{background:white;border:1px solid #dce5f0;border-radius:13px 5px 13px 13px}.bubble-link{color:#2563eb;text-decoration:underline;word-break:break-all;cursor:pointer}.file-bubble{display:flex;align-items:center;gap:7px;text-decoration:none;color:inherit;cursor:pointer}.file-bubble svg{color:#2563eb;flex:none}.file-bubble b{font-weight:500;font-size:11px;max-width:220px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.file-bubble small{color:#2563eb;font-size:9px}.img-bubble{padding:4px}.img-bubble img{max-width:220px;max-height:180px;border-radius:8px;display:block}.message-row time{color:#9aa7b8;font-size:9px;margin-top:4px}.message-row.system{align-items:center;margin:5px 0 17px}.system-line{color:#95a2b4;font-size:9px;display:flex;align-items:center;width:80%;gap:8px}.system-line:before,.system-line:after{content:'';height:1px;background:#e5ebf3;flex:1}.chat-empty{flex:1;display:grid;place-items:center;color:#98a5b7;font-size:12px}.composer{min-height:86px;border-top:1px solid #e5ebf3;padding:8px 15px;position:relative;flex:none}.composer-tools{height:28px;display:flex;gap:5px;align-items:center}.composer-tools button{border:0;background:none;color:#64748b;padding:4px;cursor:pointer}.composer-tools .quick{margin-left:auto;display:flex;align-items:center;gap:5px;color:#2563eb;font-size:10px}.composer>div:last-child{display:flex;gap:8px;align-items:flex-end}.composer textarea{min-height:36px;max-height:96px;flex:1;border:0;outline:0;border-radius:8px;background:#f0f4f9;padding:9px 11px;font-size:11px;resize:none;font-family:inherit;line-height:1.5}.send{height:36px;border:0;border-radius:8px;background:#2563eb;color:white;padding:0 13px;display:flex;align-items:center;gap:6px;cursor:pointer}.emoji-pop{position:absolute;left:14px;bottom:80px;background:white;border:1px solid #e0e7f0;border-radius:10px;padding:8px;display:grid;grid-template-columns:repeat(8,1fr);gap:2px;box-shadow:0 8px 24px rgba(30,41,59,.14);z-index:5}.emoji-pop button{border:0;background:none;font-size:16px;padding:4px;border-radius:6px;cursor:pointer}.emoji-pop button:hover{background:#f0f4f9}.template-panel{border-radius:0 14px 14px 0;display:flex;flex-direction:column;overflow:hidden}.template-panel header{height:60px;padding:0 14px;border-bottom:1px solid #e5ebf3;display:flex;align-items:center;justify-content:space-between}.template-panel header span{font-size:12px;font-weight:700;display:flex;align-items:center;gap:7px}.template-panel header svg{color:#2563eb}.template-panel header small{color:#9aa7b8;font-size:8px}.template-list{padding:12px;display:flex;flex-direction:column;gap:9px;overflow:auto}.template-list button{border:1px solid #e0e7f0;border-radius:8px;background:white;padding:8px 9px;text-align:left;cursor:pointer}.template-list button:hover{border-color:#8eb2fa;background:#f8fbff}.template-list label{display:block;color:#8392a7;font-size:9px;margin-bottom:4px}.template-list span{font-size:10px;line-height:1.45;color:#40516a}.ai-tip{margin:3px 12px;padding:10px;background:#edf4ff;color:#2563eb;border-radius:9px;display:flex;gap:7px}.ai-tip svg{flex:none}.ai-tip p{font-size:9px;color:#6a7d99;line-height:1.45}.ai-tip b{color:#315b9e;display:block}.manage{height:42px;border:0;border-top:1px solid #e5ebf3;background:white;color:#2563eb;margin-top:auto;display:flex;align-items:center;justify-content:center;gap:6px;font-size:10px;cursor:pointer}
.ai-panel{border:1px solid #e3ecf8;background:#f7faff;border-radius:10px;padding:10px;margin-bottom:12px;display:flex;flex-direction:column;gap:8px}
.ai-head{display:flex;align-items:center;justify-content:space-between;font-size:11px}
.ai-head b{color:#2563eb}
.ai-head button{border:0;background:transparent;color:#2563eb;font-size:11px;cursor:pointer}
.ai-head button:disabled{color:#9aa7b9;cursor:not-allowed}
.ai-empty{margin:0;font-size:11px;color:#8d9baf;line-height:1.6}
.ai-item{border:1px solid #dfe8f6;background:#fff;border-radius:8px;padding:8px 10px;text-align:left;font-size:12px;color:#3b4a61;line-height:1.5;cursor:pointer}
.ai-item:hover{border-color:#2563eb;color:#2563eb}
.tpl-manage{display:flex;flex-direction:column;gap:12px}.tpl-form{display:flex;gap:8px}.tpl-form input{height:34px;border:1px solid #dfe6ef;border-radius:8px;padding:0 10px;font-size:12px;outline:none}.tpl-form input:focus{border-color:#2563eb}.tpl-form .cat{width:140px;flex:none}.tpl-form .cnt{flex:1;min-width:0}.tpl-form .save{height:34px;flex:none;border:0;border-radius:8px;background:#2563eb;color:white;padding:0 14px;font-size:11px;cursor:pointer}.tpl-form .cancel{height:34px;flex:none;border:1px solid #dfe6ef;border-radius:8px;background:white;color:#64748b;padding:0 12px;font-size:11px;cursor:pointer}
.tpl-rows{max-height:340px;overflow:auto;border:1px solid #eef2f7;border-radius:9px}.tpl-row{display:grid;grid-template-columns:96px 1fr 88px;gap:10px;align-items:center;padding:9px 12px;border-bottom:1px solid #f2f5f9;font-size:11px}.tpl-row:last-child{border-bottom:0}.tpl-row.on{background:#f4f8ff}.tpl-row label{color:#8392a7;font-size:10px}.tpl-row span{color:#40516a;line-height:1.45;word-break:break-word}.tpl-row .ops{display:flex;gap:8px;justify-content:flex-end}.tpl-row .ops button{border:0;background:none;color:#2563eb;font-size:10px;cursor:pointer;padding:0}.tpl-row .ops button.del{color:#ef4444}.none{padding:20px;text-align:center;color:#9aa7b9;font-size:11px}
.link-form{display:flex;flex-direction:column;gap:14px}
.lf-row{display:flex;align-items:center;gap:10px;font-size:12px;color:#40516a}
.lf-row>span{width:66px;flex:none;color:#8392a7}
.lf-row select,.lf-num,.lf-time{height:34px;border:1px solid #dfe6ef;border-radius:8px;padding:0 10px;font-size:12px;outline:none;background:#fff;color:#40516a}
.lf-row select{flex:1;min-width:0}
.lf-num{width:120px;flex:none}
.lf-time{flex:1;min-width:0}
.lf-row select:focus,.lf-num:focus,.lf-time:focus{border-color:#2563eb}
.lf-row em{font-style:normal;color:#8392a7;font-size:11px}
.lf-col{align-items:flex-start}
.lf-interviewers{flex:1;min-width:0}
.lf-mode-hint{color:#8392a7;font-size:10px;margin-bottom:6px}
.lf-stage-hint{margin:-6px 0 0 76px;color:#9aa7b8;font-size:10px}
.lf-link-warn{margin:6px 0 0;color:#d9534f;font-size:10px}
.peer-stage{font-style:normal;font-weight:400;font-size:10px;color:#9aa7b8;min-width:0;max-width:320px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.lf-iv-list{max-height:150px;overflow:auto;border:1px solid #dfe6ef;border-radius:8px;padding:6px}
.lf-iv{display:flex;align-items:center;gap:8px;padding:6px 8px;border-radius:6px;cursor:pointer}
.lf-iv:hover{background:#f4f8ff}
.lf-iv.on{background:#edf4ff}
.lf-iv input{accent-color:#2563eb}
.lf-iv b{font-size:12px;color:#40516a;font-weight:500}
.lf-iv small{color:#9aa7b8;font-size:10px}
.lf-iv-empty{color:#9aa7b8;font-size:10px;padding:8px}
.lf-generate{height:38px;border:0;border-radius:9px;background:#2563eb;color:#fff;font-size:13px;font-weight:600;cursor:pointer}
.lf-generate:disabled{background:#c9d3df;cursor:not-allowed}
.lf-result{display:flex;flex-direction:column;gap:8px;padding:12px;border:1px solid #e6ebf2;border-radius:10px;background:#f8fafc}
.lf-result>label{font-size:11px;color:#8392a7}
.lf-link{height:34px;border:1px solid #dfe6ef;border-radius:8px;padding:0 10px;font-size:11px;color:#40516a;background:#fff;outline:none}
.lf-result-actions{display:flex;gap:10px}
.lf-copy,.lf-send{height:34px;display:flex;align-items:center;justify-content:center;gap:6px;border-radius:8px;font-size:12px;cursor:pointer}
.lf-copy{flex:none;padding:0 14px;border:1px solid #dfe6ef;background:#fff;color:#2563eb}
.lf-send{flex:1;border:0;background:#2563eb;color:#fff}
.notice-stream{flex:1;overflow:auto;background:#f8fafc;padding:18px;display:flex;flex-direction:column;gap:14px}
.notice-card{border:1px solid #e5ebf3;border-radius:12px;background:#fff;padding:14px 16px;display:flex;flex-direction:column;gap:8px}
.notice-card h3{font-size:14px;color:#26364d}
.nc-head{display:flex;align-items:center;gap:8px}
.nc-head time{margin-left:auto;color:#9aa7b8;font-size:10px}
.nc-badge{font-size:10px;padding:2px 8px;border-radius:10px;background:#eef2f7;color:#8392a7}
.nc-badge.st0{background:#fff4e5;color:#d97706}
.nc-badge.st1{background:#e7f7ee;color:#16a34a}
.nc-badge.st2{background:#fdecec;color:#dc2626}
.nc-primary{font-style:normal;font-size:10px;padding:2px 8px;border-radius:10px;background:#edf4ff;color:#2563eb}
.nc-line{font-size:12px;color:#5b6b82;line-height:1.5}
.nc-actions{display:flex;gap:10px;margin-top:4px}
.nc-accept,.nc-reject,.nc-enter{height:34px;border-radius:8px;font-size:12px;cursor:pointer;padding:0 16px}
.nc-accept{flex:1;border:0;background:#2563eb;color:#fff}
.nc-reject{border:1px solid #dfe6ef;background:#fff;color:#64748b;padding:0 18px}
.nc-enter{border:0;background:#16a34a;color:#fff}
.nc-rejected{font-size:12px;color:#9aa7b8}
.nc-expired{font-size:12px;color:#d97706}
.survey-form{display:flex;flex-direction:column;gap:12px}
.sf-tip{font-size:12px;color:#5b6b82;line-height:1.6}
.sf-empty{font-size:12px;color:#9aa7b8;text-align:center;padding:18px 0}
.sf-list{display:flex;flex-direction:column;gap:8px;max-height:320px;overflow:auto}
.sf-item{display:flex;align-items:center;gap:10px;border:1px solid #e0e7f0;border-radius:9px;padding:10px 12px;cursor:pointer}
.sf-item.on{border-color:#8eb2fa;background:#f2f7ff}
.sf-item input{accent-color:#2563eb}
.sf-item div{min-width:0}
.sf-item b{display:block;font-size:12px;color:#26364d}
.sf-item small{color:#8392a7;font-size:10px}
.sf-foot{display:flex;justify-content:flex-end;gap:10px;margin-top:4px}
.exam-paper-list{max-height:180px}
.exam-dual input[type=checkbox]{width:16px;height:16px;accent-color:#2563eb;flex:none}
.exam-dual em{font-style:normal;color:#9aa7b8;font-size:11px}
.img-bubble.img-broken{padding:9px 12px;color:#98a5b7;font-size:10px;background:#eef2f7;max-width:220px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.job-bubble{width:264px;max-width:76%;background:white;border:1px solid #dce5f0;border-radius:13px 5px 13px 13px;padding:12px 13px;cursor:pointer;transition:.18s ease}
.job-bubble:hover{border-color:#8eb2fa;box-shadow:0 6px 18px rgba(37,99,235,.1)}
.job-bubble h4{font-size:13px;font-weight:600;color:#26364d;line-height:1.4}
.jb-salary{margin-top:5px;font-size:12px;font-weight:600;color:#2563eb}
.jb-meta{margin-top:4px;font-size:11px;color:#7d8ca1;line-height:1.5}
.jb-foot{margin-top:9px;padding-top:9px;border-top:1px solid #eef2f7;font-size:11px;color:#07865e}
.invite-bubble{width:310px;max-width:80%;background:white;border:1px solid #dce5f0;border-radius:13px 5px 13px 13px;padding:12px 13px;transition:.18s ease}
.invite-bubble:hover{border-color:#8eb2fa;box-shadow:0 6px 18px rgba(37,99,235,.1)}
.ib-head{display:flex;align-items:center;gap:6px;color:#2563eb;font-size:13px;font-weight:600}
.ib-tags{display:flex;flex-wrap:wrap;gap:6px;margin-top:9px}
.ib-tags span{font-size:10px;color:#2563eb;background:#eef4ff;border-radius:6px;padding:2px 8px}
.ib-desc{margin-top:8px;font-size:12px;color:#40516a;line-height:1.55}
.ib-time{display:flex;align-items:center;gap:5px;margin-top:8px;font-size:12px;color:#1d4ed8;font-weight:600}
.ib-link{display:flex;align-items:center;justify-content:center;gap:5px;margin-top:10px;height:32px;border-radius:8px;background:#2563eb;color:white;font-size:12px;text-decoration:none}
.ib-link:hover{background:#1d4ed8}
.reschedule-bubble{width:300px;max-width:80%;background:white;border:1px solid #dce5f0;border-radius:13px 5px 13px 13px;padding:12px 13px;transition:.18s ease}
.reschedule-bubble:hover{border-color:#8eb2fa;box-shadow:0 6px 18px rgba(37,99,235,.1)}
.rb-status{margin-left:auto;font-style:normal;font-size:10px;padding:2px 8px;border-radius:6px;color:#8a6314;background:#fdf3d8}
.rb-status.approved,.rb-status.rescheduled{color:#07865e;background:#e7f7f0}
.rb-status.rejected,.rb-status.cancelled{color:#b42318;background:#fdecea}
.rb-status.ongoing{color:#07865e;background:#e7f7f0}
.rb-status.done{color:#7d8ca1;background:#eef2f7}
.ex-enter{margin-top:10px;width:100%;height:32px;border:1px solid var(--primary);border-radius:8px;background:#fff;color:var(--primary);font-size:12.5px;display:inline-flex;align-items:center;justify-content:center;gap:5px;cursor:pointer;transition:.16s ease}
.ex-enter:hover{background:var(--primary);color:#fff}
.rb-line{display:flex;gap:8px;margin-top:8px;font-size:12px;line-height:1.5}
.rb-line span{flex:none;width:64px;color:#7d8ca1}
.rb-line b{flex:1;min-width:0;color:#40516a;font-weight:500;word-break:break-word}
.rb-memo{margin-top:9px;padding-top:9px;border-top:1px solid #eef2f7;font-size:11px;color:#7d8ca1;line-height:1.55;word-break:break-word}
.call-bubble{width:280px}
.call-bubble .rb-line span{width:56px}
</style>
