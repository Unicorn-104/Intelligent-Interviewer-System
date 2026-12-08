<script setup>
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, Camera, Video, ShieldCheck, RotateCw, FileText, AlertTriangle } from '@/views/enterprise/components/icons'
import ToastMessage from '@/views/enterprise/components/ToastMessage.vue'
import FaceGuideOverlay from '@/views/enterprise/components/FaceGuideOverlay.vue'
import BaseModal from '@/views/enterprise/components/BaseModal.vue'
import { listMonitorOverview, getExamProctorToken, getSchedule } from '@/api/exam'
import { getTalentDetail, getTalentResume } from '@/api/talent'
import { Room, RoomEvent, Track } from 'livekit-client'

const route = useRoute()
const router = useRouter()
const toast = ref('')
function notify(m) { toast.value = m; setTimeout(() => { toast.value = '' }, 2400) }

const recordId = computed(() => String(route.query.recordId || ''))
const exam = ref(null)
const schedule = ref(null)
const talent = ref(null)
const resume = ref(null)
const resumeOpen = ref(false)
const connecting = ref(false)
const notFound = ref(false)
const mainOnline = ref(false)
const subOnline = ref(false)
const screenOnline = ref(false)
const mainVideo = ref(null)
const mainMiniVideo = ref(null)
const subVideo = ref(null)
const screenVideo = ref(null)

let room = null
let pollTimer = null

function fmt(t) { return t ? String(t).replace('T', ' ').slice(5, 16) : '--' }
const recordingText = computed(() => {
  const s = exam.value?.recordingStatus
  if (s == null) return '未录制'
  return { 0: '录制中', 1: '已完成', 2: '录制异常' }[s] || '未录制'
})

async function loadExam() {
  try {
    const res = await listMonitorOverview({ examState: 'ongoing', pageNum: 1, pageSize: 50 })
    const cur = (res.rows || []).find(r => String(r.recordId) === recordId.value)
    if (cur) {
      exam.value = cur
      notFound.value = false
    } else if (!exam.value) {
      notFound.value = true
    }
    return !!cur
  } catch (e) {
    notify('考试信息加载失败')
    return true
  }
}

async function loadProfile(talId, scheduleId) {
  if (!talId) return
  const [talentRes, resumeRes] = await Promise.all([
    getTalentDetail(talId).catch(() => null),
    getTalentResume(talId).catch(() => null)
  ])
  talent.value = talentRes?.data || null
  resume.value = resumeRes?.data || null
  if (scheduleId) {
    const scheduleRes = await getSchedule(scheduleId).catch(() => null)
    schedule.value = scheduleRes?.data || null
  }
}

async function connect() {
  if (!recordId.value || room) return
  connecting.value = true
  try {
    const res = await getExamProctorToken(recordId.value)
    const info = res.data || {}
    room = new Room()
    room.on(RoomEvent.TrackSubscribed, onTrack)
    room.on(RoomEvent.TrackUnsubscribed, onTrackOff)
    room.on(RoomEvent.ParticipantConnected, syncPresence)
    room.on(RoomEvent.ParticipantDisconnected, syncPresence)
    await room.connect(info.url, info.token)
    syncPresence()
    loadProfile(route.query.talId || info.talId, route.query.scheduleId || info.scheduleId)
  } catch (e) {
    notify('监考连接失败：' + (e?.message || '请检查 LiveKit 服务'))
  } finally {
    connecting.value = false
  }
}

function onTrack(track, publication, participant) {
  if (track.kind !== Track.Kind.Video) return
  const identity = participant?.identity || ''
  if (identity.startsWith('exam-main-')) {
    if (publication?.source === Track.Source.ScreenShare) {
      if (screenVideo.value) track.attach(screenVideo.value)
      screenOnline.value = true
    } else {
      if (mainVideo.value) track.attach(mainVideo.value)
      if (mainMiniVideo.value) track.attach(mainMiniVideo.value)
      mainOnline.value = true
    }
  } else if (identity.startsWith('exam-sub-')) {
    if (subVideo.value) track.attach(subVideo.value)
    subOnline.value = true
  }
}

function onTrackOff(track, publication, participant) {
  track?.detach?.()
  const identity = participant?.identity || ''
  if (identity.startsWith('exam-main-')) {
    if (publication?.source === Track.Source.ScreenShare) screenOnline.value = false
    else mainOnline.value = false
  } else if (identity.startsWith('exam-sub-')) {
    subOnline.value = false
  }
}

// 依据房间内已有发布者同步在线状态（处理进入前已发布的情况）
function syncPresence() {
  if (!room) return
  let m = false
  let s = false
  let shared = false
  room.remoteParticipants.forEach(p => {
    const identity = p.identity || ''
    const pubs = Array.from(p.trackPublications.values())
    if (identity.startsWith('exam-main-')) {
      if (pubs.some(pub => pub.source === Track.Source.Camera && pub.track)) m = true
      if (pubs.some(pub => pub.source === Track.Source.ScreenShare && pub.track)) shared = true
    }
    if (identity.startsWith('exam-sub-') && pubs.some(pub => pub.source === Track.Source.Camera && pub.track)) s = true
  })
  mainOnline.value = m
  subOnline.value = s
  screenOnline.value = shared
}

async function teardown() {
  if (room) {
    room.removeAllListeners?.()
    try { await room.disconnect() } catch (e) { /* ignore */ }
    room = null
  }
  mainOnline.value = false
  subOnline.value = false
  screenOnline.value = false
}

onMounted(async () => {
  await loadExam()
  if (!notFound.value) connect()
  // 轮询考试状态：场次结束后提示并返回列表
  pollTimer = setInterval(async () => {
    const before = !!exam.value
    const still = await loadExam()
    if (before && !still && !notFound.value) {
      notFound.value = true
      await teardown()
      notify('本场考试已结束')
    }
  }, 8000)
})
onBeforeUnmount(() => {
  if (pollTimer) clearInterval(pollTimer)
  teardown()
})
</script>

<template>
  <div class="page room-page">
    <div class="page-heading">
      <div>
        <h1><ShieldCheck :size="20" /> 监考 room · {{ exam?.candidateName || talent?.name || (notFound ? '考试不存在' : '加载中') }}</h1>
        <p>屏幕共享为主画面，主机位与副机位为辅助画面；录制由服务端自动完成</p>
      </div>
      <div class="head-ops">
        <button class="btn" @click="loadExam"><RotateCw :size="15" />刷新</button>
        <button class="btn" @click="router.push('/enterprise/exam/proctor')"><ArrowLeft :size="15" />返回列表</button>
      </div>
    </div>

    <div v-if="notFound" class="card empty-card">
      <Video :size="30" />
      <p>该考试不在进行中列表（可能已交卷或结束）</p>
      <button class="btn primary" @click="router.push('/enterprise/exam/proctor')">返回监考列表</button>
    </div>
    <template v-else-if="exam">
      <div class="detail-grid">
        <div><label>考生</label><b>{{ exam.candidateName }}</b></div>
        <div><label>应聘岗位</label><b>{{ exam.positionTitle }}</b></div>
        <div><label>考试试卷</label><b>{{ exam.paperName || '--' }}</b></div>
        <div><label>开考时间</label><b>{{ fmt(exam.startAt) }}</b></div>
        <div><label>截止时间</label><b>{{ fmt(exam.deadlineAt) }}</b></div>
        <div><label>双机位要求</label><b :class="Number(exam.forceDualCamera) === 1 ? 'danger' : ''">{{ Number(exam.forceDualCamera) === 1 ? '强制开启' : '不强制' }}</b></div>
      </div>

      <div class="room-grid">
        <div class="stage">
          <div class="main-frame">
            <video ref="mainVideo" class="main-video" :class="{ hidden: screenOnline }" autoplay muted playsinline></video>
            <video ref="screenVideo" class="main-video" :class="{ hidden: !screenOnline }" autoplay muted playsinline></video>
            <FaceGuideOverlay :video-el="mainVideo" :active="mainOnline && !screenOnline" />
            <div v-if="!screenOnline && !mainOnline" class="frame-mask">
              <Camera :size="22" />
              <span>{{ connecting ? '连接中...' : '主机位未接入' }}</span>
            </div>
            <div class="frame-badge">
              <i :class="['dot', screenOnline ? 'on' : '']"></i>{{ screenOnline ? '屏幕共享中' : '主机位画面' }}
            </div>
          </div>

          <div class="mini-row" :class="{ single: !screenOnline }">
            <figure v-if="screenOnline" class="tile">
              <div class="tile-frame">
                <video ref="mainMiniVideo" class="tile-video" autoplay muted playsinline></video>
                <div v-if="!mainOnline" class="tile-mask"><Camera :size="18" /><span>未接入</span></div>
              </div>
              <figcaption><i :class="['dot', mainOnline ? 'on' : '']"></i>主机位 · 电脑摄像头</figcaption>
            </figure>
            <figure class="tile">
              <div class="tile-frame">
                <video ref="subVideo" class="tile-video" autoplay muted playsinline></video>
                <FaceGuideOverlay :video-el="subVideo" :active="subOnline" model="blaze_face_full_range" :min-ratio="0.1" :max-ratio="0.45" />
              </div>
              <figcaption><i :class="['dot', subOnline ? 'on' : '']"></i>副机位 · 手机扫码</figcaption>
            </figure>
          </div>
        </div>

        <aside class="side">
          <section class="side-block">
            <div class="side-title">考生信息</div>
            <div class="kv"><label>姓名</label><span>{{ exam.candidateName || '—' }}</span></div>
            <div class="kv"><label>手机号</label><span>{{ talent?.phone || '—' }}</span></div>
            <div class="kv"><label>邮箱</label><span>{{ talent?.email || '—' }}</span></div>
            <div class="kv"><label>求职方向</label><span>{{ talent?.jobDirection || '—' }}</span></div>
            <div class="kv"><label>简历完整度</label><span>{{ resume?.integrity != null ? resume.integrity + '%' : '—' }}</span></div>
            <button class="btn slim" :disabled="!resume" @click="resumeOpen = true">查看简历详情</button>
          </section>

          <section class="side-block">
            <div class="side-title"><FileText :size="14" />试卷信息</div>
            <div class="kv"><label>试卷</label><span>{{ exam.paperName || schedule?.paperName || '—' }}</span></div>
            <div class="kv"><label>总分</label><span>{{ schedule?.totalScore ?? '—' }}</span></div>
            <div class="kv"><label>时长</label><span>{{ schedule?.durationMin != null ? schedule.durationMin + ' 分钟' : '—' }}</span></div>
            <div class="kv"><label>及格线</label><span>{{ schedule?.passThreshold ?? '—' }}</span></div>
          </section>

          <section class="side-block">
            <div class="side-title">监考状态</div>
            <div class="kv"><label>屏幕共享</label><span :class="screenOnline ? 'ok' : 'warn'">{{ screenOnline ? '共享中' : '未共享' }}</span></div>
            <div class="kv"><label>录制</label><span :class="exam.recordingStatus === 0 ? 'ok' : ''">{{ recordingText }}</span></div>
            <div class="kv"><label>违规次数</label><span :class="Number(exam.violationCount) > 0 ? 'warn' : ''"><AlertTriangle v-if="Number(exam.violationCount) > 0" :size="12" />{{ exam.violationCount || 0 }} 次</span></div>
          </section>
        </aside>
      </div>
      <p class="view-tip">屏幕共享中断时以主机位替代主画面；副机位需考生用手机扫描答题页二维码加入。</p>
    </template>
    <div v-else class="card empty-card">加载中...</div>

    <BaseModal v-if="resumeOpen" title="简历详情" width="560px" @close="resumeOpen = false">
      <div class="resume-body">
        <section>
          <b>教育经历</b>
          <div v-for="(edu, i) in resume?.educationList || []" :key="'edu' + i" class="resume-item">
            <span>{{ edu.school }} · {{ edu.major }} · {{ edu.degree }}</span>
            <small>{{ edu.startDate || '—' }} ~ {{ edu.endDate || '—' }}</small>
          </div>
          <p v-if="!resume?.educationList?.length" class="resume-empty">暂无教育经历</p>
        </section>
        <section>
          <b>工作经历</b>
          <div v-for="(work, i) in resume?.workList || []" :key="'work' + i" class="resume-item">
            <span>{{ work.company }} · {{ work.position }}</span>
            <small>{{ work.startDate || '—' }} ~ {{ work.endDate || '—' }}</small>
            <p v-if="work.summary">{{ work.summary }}</p>
          </div>
          <p v-if="!resume?.workList?.length" class="resume-empty">暂无工作经历</p>
        </section>
        <section>
          <b>项目经历</b>
          <div v-for="(prj, i) in resume?.projectList || []" :key="'prj' + i" class="resume-item">
            <span>{{ prj.name }}<template v-if="prj.role"> · {{ prj.role }}</template></span>
            <small>{{ prj.techStack || '—' }}</small>
            <p v-if="prj.summary">{{ prj.summary }}</p>
          </div>
          <p v-if="!resume?.projectList?.length" class="resume-empty">暂无项目经历</p>
        </section>
        <section>
          <b>技能</b>
          <div class="skill-tags">
            <span v-for="(skill, i) in resume?.skills || []" :key="'skill' + i">{{ skill.name }}</span>
          </div>
          <p v-if="!resume?.skills?.length" class="resume-empty">暂无技能标签</p>
        </section>
      </div>
      <template #footer><button class="btn primary" @click="resumeOpen = false">关闭</button></template>
    </BaseModal>

    <ToastMessage :message="toast" />
  </div>
</template>

<style scoped>
.room-page{padding-bottom:30px}
.page-heading{display:flex;justify-content:space-between;align-items:flex-end;gap:16px;margin-bottom:18px}
.page-heading h1{font-size:22px;display:flex;align-items:center;gap:8px}
.page-heading p{font-size:12px;color:var(--muted);margin-top:5px}
.head-ops{display:flex;gap:8px}
.empty-card{padding:70px 20px;text-align:center;color:var(--subtle);font-size:13px;display:flex;flex-direction:column;align-items:center;gap:14px}
.empty-card p{margin:0}
.detail-grid{display:grid;grid-template-columns:repeat(6,1fr);gap:10px;margin-bottom:16px}
.detail-grid>div{background:var(--card,#fff);border:1px solid var(--line);border-radius:11px;padding:11px 13px;display:flex;flex-direction:column;gap:4px}
.detail-grid label{font-size:10.5px;color:var(--subtle)}
.detail-grid b{font-size:13px;color:#1a3c6e;font-weight:600}
.detail-grid b.danger{color:var(--red)}
.room-grid{display:grid;grid-template-columns:1fr 300px;gap:16px;align-items:start}
.stage{display:flex;flex-direction:column;gap:12px;min-width:0}
.main-frame{position:relative;border:1px solid var(--line);border-radius:14px;overflow:hidden;background:#0f1722}
.main-video{width:100%;aspect-ratio:16/9;object-fit:contain;display:block;background:#0f1722}
.main-video.hidden{display:none}
.frame-mask{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;color:#8fa1b8;background:#0f1722;font-size:12px}
.frame-badge{position:absolute;left:12px;top:12px;height:26px;display:flex;align-items:center;gap:7px;padding:0 11px;border-radius:20px;background:rgba(15,23,34,.72);color:#dbe6f5;font-size:11.5px}
.mini-row{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.mini-row.single{grid-template-columns:1fr}
.tile{margin:0;position:relative;border:1px solid var(--line);border-radius:12px;overflow:hidden;background:#0f1722}
.tile-frame{position:relative}
.tile-video{width:100%;aspect-ratio:16/9;object-fit:cover;display:block;background:#0f1722}
.tile-mask{position:absolute;inset:0 0 34px 0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:6px;color:#8fa1b8;background:#0f1722;font-size:11.5px}
.tile figcaption{height:34px;display:flex;align-items:center;gap:7px;padding:0 12px;color:#c7d3e3;background:#16202e;font-size:11.5px}
.dot{width:8px;height:8px;border-radius:50%;background:#5a6c88;flex:none}
.dot.on{background:#3dd68c;box-shadow:0 0 0 3px rgba(61,214,140,.2)}
.side{display:flex;flex-direction:column;gap:12px}
.side-block{background:var(--card,#fff);border:1px solid var(--line);border-radius:12px;padding:13px 14px;display:flex;flex-direction:column;gap:9px}
.side-title{display:flex;align-items:center;gap:6px;font-size:13px;font-weight:700;color:#1a3c6e;border-bottom:1px dashed var(--line);padding-bottom:8px}
.kv{display:flex;justify-content:space-between;gap:10px;font-size:12px}
.kv label{color:var(--subtle);flex:none}
.kv span{color:#3c4e66;text-align:right;display:flex;align-items:center;gap:4px;word-break:break-all}
.kv span.ok{color:#1f9d63;font-weight:600}
.kv span.warn{color:#b97600;font-weight:600}
.btn.slim{height:28px;font-size:11.5px;justify-content:center}
.view-tip{margin:14px 0 0;color:var(--subtle);font-size:11.5px;line-height:1.6}
.resume-body{display:flex;flex-direction:column;gap:15px;max-height:58vh;overflow:auto}
.resume-body b{font-size:13px;color:#1a3c6e}
.resume-item{border-bottom:1px dashed var(--line);padding:7px 0;display:flex;flex-direction:column;gap:3px;font-size:12.5px;color:#3c4e66}
.resume-item small{color:var(--subtle);font-size:11px}
.resume-item p{margin:4px 0 0;font-size:12px;color:#5a6c88;line-height:1.6}
.resume-empty{margin:6px 0 0;font-size:11.5px;color:var(--subtle)}
.skill-tags{display:flex;flex-wrap:wrap;gap:6px;margin-top:6px}
.skill-tags span{background:#eef2f8;color:#5a6c88;border-radius:6px;padding:3px 9px;font-size:11px}
@media(max-width:1100px){.detail-grid{grid-template-columns:repeat(3,1fr)}.room-grid{grid-template-columns:1fr}.side{flex-direction:row;flex-wrap:wrap}.side-block{flex:1;min-width:240px}}
@media(max-width:760px){.mini-row{grid-template-columns:1fr}.page-heading{flex-direction:column;align-items:flex-start}}
</style>
