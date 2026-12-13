<template>
  <div class="candidate-page--exam-room">
  <div class="room">
    <!-- 答题界面 -->
    <template v-if="stage === 'doing'">
      <header class="topbar">
        <div class="top-title">
          <strong>{{ paper.paperName }}</strong>
          <span>{{ paper.positionTitle }}</span>
        </div>
        <div class="top-clock" :class="{ danger: remainingSec <= 300 }">
          <span class="clock-dot"></span>{{ clockText }}
        </div>
        <div class="top-right">
          <span class="save-state" :class="saveState">{{ saveStateText }}</span>
          <button class="submit-btn" type="button" @click="confirmOpen = true">交 卷</button>
        </div>
      </header>

      <!-- 强制双机位掉线持续告警 -->
      <div v-if="dualOffline" class="mon-alert" role="alert">
        <span class="mon-alert-icon">!</span>
        <div class="mon-alert-text">
          <b>副机位已断开</b>
          <span>请立即用手机重新扫码加入副机位（右侧监考区可查看二维码），已断开 {{ offlineText }}。持续断开可能影响本次考试的有效性。</span>
        </div>
      </div>

      <main class="body">
        <section class="paper">
          <div class="q-head">
            <span class="q-no">第 {{ current + 1 }} / {{ questions.length }} 题</span>
            <span class="q-type">{{ typeName(curQuestion.type) }}</span>
            <span class="q-score">{{ curQuestion.score }} 分</span>
          </div>
          <div class="q-content">{{ curQuestion.content }}</div>

          <!-- 单选/判断 -->
          <div v-if="curQuestion.type === 1 || curQuestion.type === 3" class="options">
            <label v-for="(opt, i) in curOptions" :key="i" class="option" :class="{ picked: answers[curQuestion.questionId] === optValue(curQuestion, i) }">
              <input type="radio" :name="'q' + curQuestion.questionId"
                     :value="optValue(curQuestion, i)" v-model="answers[curQuestion.questionId]" @change="markDirty" />
              <span class="opt-key">{{ optKey(i) }}</span><span class="opt-text">{{ opt }}</span>
            </label>
          </div>

          <!-- 多选 -->
          <div v-else-if="curQuestion.type === 2" class="options">
            <label v-for="(opt, i) in curOptions" :key="i" class="option" :class="{ picked: multiPicked(i) }">
              <input type="checkbox" :checked="multiPicked(i)" @change="toggleMulti(i)" />
              <span class="opt-key">{{ optKey(i) }}</span><span class="opt-text">{{ opt }}</span>
            </label>
          </div>

          <!-- 简答/编程 -->
          <div v-else class="written">
            <textarea v-model="answers[curQuestion.questionId]" rows="10"
                      :class="{ mono: curQuestion.type === 5 }"
                      placeholder="请输入你的作答内容..." @input="markDirty"></textarea>
          </div>

          <div class="pager">
            <button type="button" class="page-btn" :disabled="current === 0" @click="current--">上一题</button>
            <button type="button" class="page-btn" :disabled="current === questions.length - 1" @click="current++">下一题</button>
          </div>
        </section>

        <aside class="side">
          <div class="side-title">答题卡</div>
          <div class="grid">
            <button v-for="(q, i) in questions" :key="q.questionId" type="button"
                    class="grid-btn" :class="{ answered: isAnswered(q), active: i === current }"
                    @click="current = i">{{ i + 1 }}</button>
          </div>
          <div class="side-legend">
            <span><i class="dot picked"></i>已作答</span><span><i class="dot"></i>未作答</span>
          </div>
          <div class="side-stat">已答 {{ answeredCount }} / {{ questions.length }} 题</div>

          <div class="monitor" :class="{ 'monitor-bad': dualOffline }">
            <div class="side-title">双机位监考<span v-if="forceDual" class="mon-force">必开</span></div>
            <div class="mon-row">
              <span class="mon-label"><i class="dot-state" :class="mainStateClass"></i>主机位（电脑摄像头）</span>
            </div>
            <div v-show="mainStatus === 'live'" class="mon-video-wrap">
              <video ref="mainVideo" class="mon-video" autoplay muted playsinline></video>
              <FaceGuideOverlay :video-el="mainVideo" :active="mainStatus === 'live'" mode="detect" @state-change="onFaceState" />
            </div>
            <div v-if="mainStatus === 'connecting'" class="mon-note">主机位连接中...</div>
            <div v-else-if="mainStatus === 'error'" class="mon-note err">{{ mainError || '主机位连接失败，不影响作答' }}</div>
            <div v-else-if="mainStatus === 'idle'" class="mon-note">主机位未开启</div>
            <div class="mon-row">
              <span class="mon-label"><i class="dot-state" :class="subStateClass"></i>副机位（手机扫码）</span>
              <span class="mon-sub-state">{{ subStateText }}</span>
            </div>
            <div v-if="subVideoLive" class="mon-qr"><video ref="subVideo" class="mon-sub-video" autoplay muted playsinline></video></div>
            <div v-else-if="subUrl" class="mon-qr"><canvas ref="subQr"></canvas><div class="mon-qr-tip">手机扫码加入副机位</div></div>
            <div v-else class="mon-note">二维码生成中...</div>
            <button v-if="mainStatus !== 'live'" class="mon-btn" type="button" @click="startMainCamera">开启主机位摄像头</button>
          </div>
        </aside>
      </main>

      <!-- 主机位姿态提醒：异常 10 秒未恢复记为违规 -->
      <div v-if="faceAlert" class="mask">
        <div class="dialog face-dialog">
          <h3>{{ faceAlert.title }}</h3>
          <p>{{ faceAlert.message }}</p>
          <div v-if="!faceAlert.cheat" class="face-count" :class="{ danger: faceAlert.sec <= 3 }">{{ faceAlert.sec }}s</div>
          <p class="face-hint">{{ faceAlert.cheat ? '本次考试已记录疑似作弊行为。' : '请在倒计时结束前回到画面并保持合适距离，否则视为作弊。' }}</p>
          <div class="dialog-actions">
            <button v-if="faceAlert.cheat" type="button" class="solid" @click="dismissFaceAlert">知道了</button>
          </div>
        </div>
      </div>

      <!-- 交卷确认 -->
      <div v-if="confirmOpen" class="mask" @click.self="confirmOpen = false">
        <div class="dialog">
          <h3>确认交卷？</h3>
          <p v-if="unanswered">还有 <strong>{{ unanswered }}</strong> 题未作答，交卷后无法继续修改。</p>
          <p v-else>全部题目已作答，确认交卷后无法修改。</p>
          <p v-if="!allowEarly" class="warn">本场考试不允许提前交卷，时间用尽后将自动交卷。</p>
          <div class="dialog-actions">
            <button type="button" class="ghost" @click="confirmOpen = false">继续作答</button>
            <button type="button" class="solid" :disabled="!allowEarly || submitting" @click="doSubmit(false)">确认交卷</button>
          </div>
        </div>
      </div>
      <!-- 屏幕共享中断：不可关闭遮罩，必须恢复共享或交卷 -->
      <div v-if="shareLost" class="mask">
        <div class="dialog">
          <h3>屏幕共享已停止，请立即恢复</h3>
          <p>监考需要你持续共享整个屏幕，共享中断不会暂停答题计时。</p>
          <p class="warn" v-if="shareLostSec > 0">
            已中断 {{ shareLostSec }} 秒{{ shareLostSec >= 30 ? '，本场已记录一次违规' : '，超过 30 秒将记为违规' }}
          </p>
          <div class="dialog-actions">
            <button type="button" class="solid" :disabled="sharing" @click="shareScreen">{{ sharing ? '请在弹窗中选择…' : '重新共享屏幕' }}</button>
            <button type="button" class="ghost" @click="confirmOpen = true">交 卷</button>
          </div>
        </div>
      </div>
    </template>

    <!-- 开考准备：必须先共享屏幕 -->
    <div v-else-if="stage === 'precheck'" class="center">
      <div class="center-card precheck-card">
        <h2>开考准备</h2>
        <p class="precheck-sub">{{ paper.positionTitle }} · {{ paper.paperName }}</p>
        <div class="precheck-video-wrap" v-show="mainStatus === 'live'">
          <video ref="preMainVideo" class="precheck-video" autoplay muted playsinline></video>
        </div>
        <ul class="precheck-list">
          <li :class="{ ok: mainStatus === 'live' }"><i>{{ mainStatus === 'live' ? '✓' : '·' }}</i>主机位摄像头已开启</li>
          <li v-if="forceDual" :class="{ ok: subInfo.subOnline }"><i>{{ subInfo.subOnline ? '✓' : '·' }}</i>副机位手机已连接</li>
          <li :class="{ ok: screenShared }"><i>{{ screenShared ? '✓' : '·' }}</i>屏幕共享已开启（本场必须共享）</li>
        </ul>
        <p v-if="!screenSupported" class="warn precheck-tip">当前浏览器不支持屏幕共享，请使用桌面版 Chrome / Edge 并在 HTTPS 下打开后重试。</p>
        <p v-else-if="mainStatus === 'error'" class="warn precheck-tip">{{ mainError || '主机位开启失败' }}</p>
        <div class="precheck-share">
          <button type="button" class="solid" :disabled="sharing || !screenSupported" @click="shareScreen">
            {{ screenShared ? '重新选择共享屏幕' : sharing ? '请在弹窗中选择屏幕…' : '共享屏幕' }}
          </button>
          <span class="precheck-hint">共享整个屏幕，便于监考老师同步查看作答过程</span>
        </div>
        <p v-if="beginError" class="warn precheck-tip">{{ beginError }}</p>
        <div class="precheck-actions">
          <button type="button" class="solid" :disabled="!canBegin || beginning" @click="doBegin">
            {{ beginning ? '正在开始…' : canBegin ? '开始考试（开始计时）' : beginBlockedText }}
          </button>
          <a :href="appHref('/exam')" class="ghost-link">返回笔试列表</a>
        </div>
      </div>
    </div>

    <!-- 加载 / 已交卷 / 出错 -->
    <div v-else class="center">
      <div v-if="stage === 'loading'" class="center-card">正在进入考试...</div>
      <div v-else-if="stage === 'done'" class="center-card">
        <div class="done-icon">✓</div>
        <h2>{{ autoSubmitted ? '时间用尽，已自动交卷' : '交卷成功' }}</h2>
        <p>你的答卷已提交，成绩与报告将在企业评阅后生成。</p>
        <a :href="appHref('/exam')">返回笔试列表</a>
      </div>
      <div v-else class="center-card error">
        <h2>无法进入考试</h2>
        <p>{{ loadError }}</p>
        <a :href="appHref('/exam')">返回笔试列表</a>
      </div>
    </div>
  </div>
  </div>
</template>

<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Room, Track, RoomEvent } from 'livekit-client'
import QRCode from 'qrcode'
import { getExamEntry, getExamMonitor, prepareExam, reportExamViolation, saveExamAnswers, startExam, submitExam } from '@/api/agent/exam'
import { appHref } from '@/utils/agentNavigation'
import FaceGuideOverlay from '@/views/agent/components/FaceGuideOverlay.vue'
import { userAppUrl } from '@/utils/appLink'
import { resolveLivekitUrl } from '@/utils/livekitUrl'

const route = useRoute()
const router = useRouter()
const scheduleId = String(route.query.scheduleId || '')

const stage = ref('loading') // loading | doing | done | error
const loadError = ref('')
const paper = ref({})
const questions = ref([])
const current = ref(0)
const answers = reactive({})
const recordId = ref(null)
let pageTitle = ''
const remainingSec = ref(0)
const saveState = ref('idle') // idle | saving | saved | offline
const dirty = ref(false)
const confirmOpen = ref(false)
const submitting = ref(false)
const autoSubmitted = ref(false)
const allowEarly = ref(true)

// 双机位监考
const mainVideo = ref(null)
const subQr = ref(null)
const subVideo = ref(null)
const subVideoLive = ref(false)
const mainStatus = ref('idle') // idle | connecting | live | error
const mainError = ref('')
const subInfo = ref({ subStatus: 0, subOnline: false })
const offlineSince = ref(0)
const offlineSec = ref(0)
const forceDual = ref(false)
const subUrl = ref('')
let lkRoom = null
let subPollTimer = null

// 开考准备与屏幕共享
const preMainVideo = ref(null)
const screenSupported = ref(!!(navigator.mediaDevices && navigator.mediaDevices.getDisplayMedia))
const screenShared = ref(false)
const sharing = ref(false)
const beginning = ref(false)
const beginError = ref('')
const shareLost = ref(false)
const shareLostSec = ref(0)
let screenTrack = null
let shareLostTimer = null
let violationReported = false
let autosaveIntervalMs = 30000

let tickTimer = null
let autosaveTimer = null
const onlineHandler = () => { if (dirty.value) flushSave() }

const mainStateClass = computed(() => ({
  idle: 'gray', connecting: 'orange', live: 'green', error: 'red'
}[mainStatus.value]))
const subStateClass = computed(() => subInfo.value.subOnline ? 'green' : 'gray')
const dualOffline = computed(() => forceDual.value && stage.value === 'doing' && !subInfo.value.subOnline)
const offlineText = computed(() => {
  const s = offlineSec.value
  return `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`
})
const subStateText = computed(() => {
  if (subInfo.value.subOnline) return '副机位在线'
  if (subInfo.value.subStatus === 2) return '副机位已断开'
  return '副机位未加入'
})

const curQuestion = computed(() => questions.value[current.value] || {})
const curOptions = computed(() => {
  const q = curQuestion.value
  if (q.options && q.options.length) return q.options
  return q.type === 3 ? ['对', '错'] : []
})
const clockText = computed(() => {
  const s = Math.max(0, remainingSec.value)
  const h = Math.floor(s / 3600)
  const m = Math.floor((s % 3600) / 60)
  const sec = s % 60
  const mm = String(m).padStart(2, '0')
  const ss = String(sec).padStart(2, '0')
  return h > 0 ? `${h}:${mm}:${ss}` : `${mm}:${ss}`
})
const answeredCount = computed(() => questions.value.filter(isAnswered).length)
const unanswered = computed(() => questions.value.length - answeredCount.value)
const saveStateText = computed(() => ({
  idle: '', saving: '保存中...', saved: '已保存', offline: '网络断开，恢复后自动续传'
}[saveState.value]))
const canBegin = computed(() => screenSupported.value && mainStatus.value === 'live'
  && (!forceDual.value || subInfo.value.subOnline) && screenShared.value)
const beginBlockedText = computed(() => {
  if (!screenSupported.value) return '当前浏览器不支持屏幕共享'
  if (mainStatus.value !== 'live') return '请先开启主机位摄像头'
  if (forceDual.value && !subInfo.value.subOnline) return '请先连接副机位'
  if (!screenShared.value) return '请先共享屏幕'
  return ''
})

function typeName(t) {
  return { 1: '单选题', 2: '多选题', 3: '判断题', 4: '简答题', 5: '编程题' }[t] || '题目'
}
function optKey(i) {
  return String.fromCharCode(65 + i)
}
function optValue(q, i) {
  // 判断题无选项时以 对/错 作为作答值，其余按选项字母
  if (q.type === 3 && !(q.options && q.options.length)) return i === 0 ? '对' : '错'
  return optKey(i)
}
function isAnswered(q) {
  const v = answers[q.questionId]
  return v !== undefined && v !== null && String(v).trim() !== ''
}
function multiPicked(i) {
  const v = answers[curQuestion.value.questionId] || ''
  return v.includes(optKey(i))
}
function toggleMulti(i) {
  const qid = curQuestion.value.questionId
  const set = new Set((answers[qid] || '').split(''))
  const key = optKey(i)
  if (set.has(key)) set.delete(key)
  else set.add(key)
  answers[qid] = Array.from(set).sort().join('')
  markDirty()
}
function markDirty() {
  dirty.value = true
}

function answersArray() {
  return Object.keys(answers).map(qid => ({ questionId: Number(qid), content: answers[qid] == null ? '' : String(answers[qid]) }))
}

async function flushSave() {
  if (!recordId.value) return
  saveState.value = 'saving'
  try {
    const res = await saveExamAnswers(recordId.value, answersArray())
    const d = res.data || {}
    if (d.timeout || d.submitted) {
      autoSubmitted.value = true
      stage.value = 'done'
      stopTimers()
      teardownMonitor()
      return
    }
    remainingSec.value = d.remainingSec ?? remainingSec.value
    dirty.value = false
    saveState.value = 'saved'
  } catch (e) {
    saveState.value = 'offline'
  }
}

async function doSubmit(auto) {
  if (submitting.value) return
  submitting.value = true
  try {
    const res = await submitExam(recordId.value, answersArray())
    const d = res.data || {}
    autoSubmitted.value = !!(d.auto || auto)
    stage.value = 'done'
    stopTimers()
    teardownMonitor()
  } catch (e) {
    loadError.value = e?.message || '交卷失败，请检查网络后重试'
    if (auto) { stage.value = 'error'; stopTimers() }
  } finally {
    submitting.value = false
    confirmOpen.value = false
  }
}

function stopTimers() {
  if (tickTimer) clearInterval(tickTimer)
  if (autosaveTimer) clearInterval(autosaveTimer)
  if (subPollTimer) clearInterval(subPollTimer)
  tickTimer = null
  autosaveTimer = null
  subPollTimer = null
  if (pageTitle) document.title = pageTitle
}

let monitorInfo = null
// 主机位姿态异常提醒：异常持续 10 秒未恢复记为违规
const FACE_ALERT_SECONDS = 10
const FACE_MSG = { far: '距离过远，请靠近镜头', near: '距离过近，请后退一些', none: '未检测到人脸，请回到画面中' }
const faceAlert = ref(null)
let faceCountTimer = null

function clearFaceCountdown() {
  if (faceCountTimer) {
    clearInterval(faceCountTimer)
    faceCountTimer = null
  }
}

function onFaceState(next) {
  if (stage.value !== 'doing') return
  if (next === 'ok') {
    if (faceAlert.value && !faceAlert.value.cheat) {
      clearFaceCountdown()
      faceAlert.value = null
    }
    return
  }
  if (faceAlert.value?.cheat) return
  if (faceAlert.value) {
    faceAlert.value.message = FACE_MSG[next] || faceAlert.value.message
    return
  }
  faceAlert.value = { title: '请回到画面', message: FACE_MSG[next] || '', sec: FACE_ALERT_SECONDS, cheat: false, type: next }
  faceCountTimer = setInterval(() => {
    if (!faceAlert.value) {
      clearFaceCountdown()
      return
    }
    faceAlert.value.sec -= 1
    if (faceAlert.value.sec <= 0) {
      const type = faceAlert.value.type
      clearFaceCountdown()
      faceAlert.value = { title: '已记录违规行为', message: '连续 10 秒未回到画面或调整距离，本次考试已记录疑似作弊行为。', sec: 0, cheat: true, type }
      // 违规落库，企业端监考与成绩报告可见
      reportExamViolation(recordId.value, type, FACE_ALERT_SECONDS)
        .then((res) => {
          const count = res?.data?.violationCount
          if (count != null && faceAlert.value?.cheat) {
            faceAlert.value.message = `连续 10 秒未回到画面或调整距离，已记录疑似作弊行为（累计 ${count} 次）。`
          }
        })
        .catch(() => { /* 上报失败不阻断作答，下次违规重试 */ })
    }
  }, 1000)
}

function dismissFaceAlert() {
  faceAlert.value = null
}

function applySubInfo(sub) {
  subInfo.value = sub || { subStatus: 0, subOnline: false }
  if (subInfo.value.subOnline) {
    offlineSince.value = 0
    offlineSec.value = 0
  } else if (forceDual.value && stage.value === 'doing' && !offlineSince.value) {
    // 强制双机位：记录掉线起点，供顶部持续告警计时
    offlineSince.value = Date.now()
  }
  updateTitleAlert()
}

// 浏览器标签页也持续提示，切到其他页面时仍能看到掉线状态
function updateTitleAlert() {
  if (!pageTitle) return
  document.title = dualOffline.value ? `【副机位断开】${pageTitle}` : pageTitle
}

async function loadMonitor() {
  if (!recordId.value) return
  try {
    const res = await getExamMonitor(recordId.value)
    monitorInfo = res.data || {}
    forceDual.value = Number(monitorInfo.forceDualCamera) === 1
    applySubInfo(monitorInfo.sub)
    // 副机位地址按当前部署位置拼接，兼容 /user/ 子路径
    subUrl.value = userAppUrl(monitorInfo.subUrl || '')
    await nextTick()
    if (subQr.value && subUrl.value) {
      await QRCode.toCanvas(subQr.value, subUrl.value, { width: 150, margin: 1 })
    }
  } catch (e) { /* 监考信息获取失败不阻断作答 */ }
  if (!subPollTimer) {
    subPollTimer = setInterval(async () => {
      try {
        const res = await getExamMonitor(recordId.value)
        applySubInfo((res.data || {}).sub)
      } catch (e) { /* 忽略轮询错误 */ }
    }, 5000)
  }
}

async function startMainCamera() {
  if (!monitorInfo || mainStatus.value === 'connecting' || mainStatus.value === 'live') return
  mainStatus.value = 'connecting'
  mainError.value = ''
  try {
    if (!lkRoom) {
      lkRoom = new Room()
      // 订阅副机位（手机）视频，接入右侧预览
      lkRoom.on(RoomEvent.TrackSubscribed, (track) => {
        if (track.kind !== Track.Kind.Video) return
        subVideoLive.value = true
        nextTick(() => { if (subVideo.value) track.attach(subVideo.value) })
      })
      lkRoom.on(RoomEvent.TrackUnsubscribed, () => { subVideoLive.value = false })
      // 本地屏幕共享被停止（浏览器“停止共享”或轨道结束）时进入中断告警
      lkRoom.on(RoomEvent.LocalTrackUnpublished, (pub) => {
        if (pub && pub.source === Track.Source.ScreenShare) onScreenShareStopped()
      })
    }
    await lkRoom.connect(resolveLivekitUrl(monitorInfo.url), monitorInfo.token)
    await lkRoom.localParticipant.setCameraEnabled(true)
    mainStatus.value = 'live'
    attachCameraTrack()
  } catch (e) {
    mainStatus.value = 'error'
    mainError.value = e?.message || '摄像头连接失败'
  }
}

function teardownMonitor() {
  subVideoLive.value = false
  clearShareLostTimer()
  shareLost.value = false
  screenShared.value = false
  if (screenTrack) {
    try { screenTrack.stop() } catch (e) { /* ignore */ }
    screenTrack = null
  }
  if (lkRoom) {
    try { lkRoom.localParticipant.setCameraEnabled(false) } catch (e) { /* ignore */ }
    try { lkRoom.disconnect() } catch (e) { /* ignore */ }
    lkRoom = null
  }
}

function clearShareLostTimer() {
  if (shareLostTimer) {
    clearInterval(shareLostTimer)
    shareLostTimer = null
  }
}

function triggerShareLost() {
  shareLost.value = true
  if (shareLostTimer) return
  shareLostSec.value = 0
  violationReported = false
  shareLostTimer = setInterval(() => {
    shareLostSec.value += 1
    // 中断超过 30 秒未恢复：记录一次违规（type=screen），落库后监考端可见
    if (shareLostSec.value >= 30 && !violationReported && recordId.value) {
      violationReported = true
      reportExamViolation(recordId.value, 'screen', 30).catch(() => { violationReported = false })
    }
  }, 1000)
}

async function shareScreen() {
  if (!lkRoom || !screenSupported.value || sharing.value) return
  sharing.value = true
  try {
    const stream = await navigator.mediaDevices.getDisplayMedia({ video: true, audio: false })
    const track = stream.getVideoTracks()[0]
    if (!track) throw new Error('未获取到屏幕画面')
    if (screenTrack) {
      try { await lkRoom.localParticipant.unpublishTrack(screenTrack) } catch (e) { /* ignore */ }
      try { screenTrack.stop() } catch (e) { /* ignore */ }
      screenTrack = null
    }
    await lkRoom.localParticipant.publishTrack(track, { source: Track.Source.ScreenShare })
    screenTrack = track
    screenShared.value = true
    shareLost.value = false
    clearShareLostTimer()
    // 浏览器“停止共享”时轨道结束，交由 LocalTrackUnpublished 统一处理
    track.addEventListener('ended', () => { onScreenShareStopped() })
  } catch (e) {
    // 用户取消选择或无权限：保持未共享状态，按钮文案继续提示需共享
  } finally {
    sharing.value = false
  }
}

function onScreenShareStopped() {
  screenShared.value = false
  screenTrack = null
  if (stage.value === 'doing') {
    triggerShareLost()
  }
}

function attachCameraTrack() {
  const track = lkRoom?.localParticipant.getTrackPublication(Track.Source.Camera)?.track
  if (!track) return
  const el = stage.value === 'precheck' ? preMainVideo.value : mainVideo.value
  if (el) track.attach(el)
}

// 进入答题页后把已发布的摄像头、副机位画面挂到答题页的视频元素上
function attachDoingVideos() {
  attachCameraTrack()
  lkRoom?.remoteParticipants.forEach((p) => {
    p.trackPublications.forEach((pub) => {
      if (pub.track && pub.track.kind === Track.Kind.Video) {
        if (subVideo.value) pub.track.attach(subVideo.value)
        subVideoLive.value = true
      }
    })
  })
  // 开考准备阶段答题页尚未渲染，二维码画布切到答题页后补画
  if (subQr.value && subUrl.value) {
    QRCode.toCanvas(subQr.value, subUrl.value, { width: 150, margin: 1 }).catch(() => {})
  }
}

async function doBegin() {
  if (!canBegin.value || beginning.value) return
  beginning.value = true
  beginError.value = ''
  try {
    const res = await startExam(scheduleId)
    const d = res.data || {}
    if (d.submitted) {
      autoSubmitted.value = !!d.auto
      stage.value = 'done'
      teardownMonitor()
      return
    }
    recordId.value = d.recordId
    paper.value = d
    questions.value = d.questions || []
    questions.value.forEach(q => { answers[q.questionId] = q.answer || '' })
    remainingSec.value = d.remainingSec || 0
    stage.value = 'doing'
    await nextTick()
    attachDoingVideos()
    tickTimer = setInterval(() => {
      remainingSec.value--
      if (offlineSince.value) offlineSec.value = Math.floor((Date.now() - offlineSince.value) / 1000)
      if (remainingSec.value <= 0) {
        stopTimers()
        doSubmit(true)
      }
    }, 1000)
    autosaveTimer = setInterval(() => { if (dirty.value) flushSave() }, autosaveIntervalMs)
    window.addEventListener('online', onlineHandler)
  } catch (e) {
    beginError.value = e?.message || e?.msg || '开始考试失败，请重试'
  } finally {
    beginning.value = false
  }
}

async function init() {
  if (!scheduleId) {
    loadError.value = '缺少考试安排参数'
    stage.value = 'error'
    return
  }
  try {
    // 强制双机位：续考或直接打开答题页时，副机位未在线必须先回设备检测页
    const entryRes = await getExamEntry(scheduleId)
    const entry = entryRes.data || {}
    paper.value = { ...entry }
    forceDual.value = Number(entry.forceDualCamera) === 1
    if (forceDual.value) {
      if (!entry.recordId) {
        router.replace({ path: '/exam-prep', query: { scheduleId } })
        return
      }
      const monitor = await getExamMonitor(entry.recordId).catch(() => null)
      if (!monitor?.data?.sub?.subOnline) {
        router.replace({ path: '/exam-prep', query: { scheduleId } })
        return
      }
    }

    // 交卷规则：自动保存间隔 / 是否允许提前交卷（兼容新旧键名）
    const rule = entry.submitRule || {}
    const interval = Number(rule.autosaveInterval ?? rule.saveIntervalSec ?? 30)
    autosaveIntervalMs = Math.max(5, interval) * 1000
    allowEarly.value = rule.allowEarly !== false && rule.allowEarlySubmit !== false

    // 确保存在设备检测记录：用于开考前获取监考令牌、副机位与发布屏幕共享
    let rid = entry.recordId
    if (!rid) {
      const prep = await prepareExam(scheduleId)
      rid = prep.data?.recordId
    }
    if (!rid) throw new Error('考试记录创建失败，请重试')
    recordId.value = rid

    // 进入开考准备：设备就绪并强制共享屏幕后才可开始计时
    stage.value = 'precheck'
    await loadMonitor()
    startMainCamera()
  } catch (e) {
    loadError.value = e?.message || '进入考试失败'
    stage.value = 'error'
  }
}

onMounted(() => {
  pageTitle = document.title
  init()
})
onBeforeUnmount(() => {
  stopTimers()
  teardownMonitor()
  clearFaceCountdown()
  window.removeEventListener('online', onlineHandler)
  if (stage.value === 'doing' && dirty.value) flushSave()
})
</script>

<style scoped>
*{box-sizing:border-box}:where(.candidate-page--exam-room){margin:0;color:#172B4D;background:#F5F7FA;font-family:"PingFang SC","Microsoft YaHei",system-ui,sans-serif}
.room{min-height:100vh;display:flex;flex-direction:column}
.topbar{height:56px;display:flex;align-items:center;justify-content:space-between;gap:16px;padding:0 22px;border-bottom:1px solid #E6EBF2;background:#fff;position:sticky;top:0;z-index:5}
.top-title{display:flex;flex-direction:column;min-width:0}
.top-title strong{color:#1A3C6E;font-size:14px;overflow:hidden;white-space:nowrap;text-overflow:ellipsis}
.top-title span{color:#96A3B5;font-size:10px}
.top-clock{display:flex;align-items:center;gap:7px;padding:6px 14px;border-radius:8px;color:#1A3C6E;background:#EDF3FC;font-size:16px;font-weight:800;font-variant-numeric:tabular-nums}
.top-clock.danger{color:#D94B55;background:#FCEDEF}
.clock-dot{width:8px;height:8px;border-radius:50%;background:currentColor}
.top-right{display:flex;align-items:center;gap:14px}
.save-state{color:#20A36F;font-size:11px}
.save-state.offline{color:#D94B55}
.save-state.saving{color:#D88725}
.submit-btn{height:34px;padding:0 18px;border:0;border-radius:7px;color:#fff;background:#2B7FFF;font-size:12px;font-weight:700;cursor:pointer}
.body{flex:1;width:min(1240px,100% - 44px);margin:0 auto;padding:20px 0 40px;display:grid;grid-template-columns:minmax(0,1fr) 260px;gap:18px;align-items:start}
.paper{padding:24px 26px;border:1px solid #E6EBF2;border-radius:12px;background:#fff}
.q-head{display:flex;align-items:center;gap:10px}
.q-no{color:#1A3C6E;font-size:14px;font-weight:800}
.q-type{padding:3px 9px;border-radius:5px;color:#2B7FFF;background:#EAF2FF;font-size:11px}
.q-score{margin-left:auto;color:#D88725;font-size:12px;font-weight:700}
.q-content{margin:16px 0 18px;color:#17233F;font-size:15px;line-height:1.7;white-space:pre-wrap}
.options{display:flex;flex-direction:column;gap:10px}
.option{display:flex;align-items:center;gap:12px;padding:12px 14px;border:1px solid #E2E9F3;border-radius:9px;cursor:pointer;font-size:13px;transition:border-color .15s, background .15s}
.option:hover{border-color:#B9CFEF}
.option.picked{border-color:#2B7FFF;background:#F3F8FF}
.option input{accent-color:#2B7FFF}
.opt-key{width:24px;height:24px;display:grid;place-items:center;border-radius:50%;color:#647894;background:#EEF2F7;font-size:11px;font-weight:800}
.option.picked .opt-key{color:#fff;background:#2B7FFF}
.opt-text{flex:1}
.written textarea{width:100%;padding:12px 14px;border:1px solid #E2E9F3;border-radius:9px;color:#17233F;background:#FBFCFE;font-size:13px;line-height:1.7;resize:vertical}
.written textarea:focus{border-color:#2B7FFF;outline:none}
.written textarea.mono{font-family:Consolas,Menlo,monospace}
.pager{display:flex;justify-content:space-between;margin-top:20px}
.page-btn{height:36px;padding:0 20px;border:1px solid #C8D9F0;border-radius:8px;color:#2B7FFF;background:#fff;font-size:12px;font-weight:700;cursor:pointer}
.page-btn:disabled{color:#A9B5C5;border-color:#E6EBF2;cursor:not-allowed}
.side{position:sticky;top:76px;padding:18px;border:1px solid #E6EBF2;border-radius:12px;background:#fff}
.side-title{color:#1A3C6E;font-size:13px;font-weight:800}
.grid{display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:8px;margin-top:12px}
.grid-btn{height:32px;border:1px solid #E2E9F3;border-radius:7px;color:#647894;background:#F8FAFD;font-size:11px;font-weight:700;cursor:pointer}
.grid-btn.answered{border-color:#B7E3CE;color:#20A36F;background:#E9F7F1}
.grid-btn.active{border-color:#2B7FFF;color:#fff;background:#2B7FFF}
.side-legend{display:flex;gap:14px;margin-top:12px;color:#96A3B5;font-size:10px}
.dot{display:inline-block;width:9px;height:9px;margin-right:4px;border-radius:3px;background:#EEF2F7;border:1px solid #E2E9F3}
.dot.picked{background:#E9F7F1;border-color:#B7E3CE}
.side-stat{margin-top:10px;color:#647894;font-size:11px}
.monitor{margin-top:16px;padding-top:14px;border-top:1px solid #EEF2F7}
.monitor-bad{border-top-color:#FCA5A5;background:#FFF7F7;border-radius:10px;padding:12px 10px;margin-top:12px}
.mon-alert{width:min(1240px,100% - 44px);margin:12px auto 0;display:flex;align-items:center;gap:10px;padding:10px 14px;border:1px solid #FCA5A5;border-left:4px solid #DC2626;border-radius:8px;background:#FEF2F2;color:#991B1B}
.mon-alert-icon{flex:none;width:20px;height:20px;border-radius:50%;background:#DC2626;color:#fff;font-weight:700;text-align:center;line-height:20px;animation:candidate-page--exam-room-mon-pulse 1.2s infinite}
.mon-alert-text{display:flex;flex-direction:column;gap:2px;font-size:12px;line-height:1.5}
.mon-alert-text b{font-size:13px}
.mon-alert-text span{color:#B4232B}
@keyframes candidate-page--exam-room-mon-pulse{0%,100%{opacity:1}50%{opacity:.35}}
.monitor .side-title{display:flex;align-items:center;gap:6px}
.mon-force{padding:1px 6px;border-radius:4px;color:#D94B55;background:#FCEDEF;font-size:9px;font-weight:700}
.mon-row{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-top:10px}
.mon-label{display:flex;align-items:center;gap:6px;color:#53647B;font-size:11px}
.dot-state{width:8px;height:8px;border-radius:50%;background:#C3CEDD}
.dot-state.green{background:#20A36F}
.dot-state.orange{background:#D88725}
.dot-state.red{background:#D94B55}
.dot-state.gray{background:#C3CEDD}
.mon-sub-state{color:#96A3B5;font-size:10px}
.mon-video-wrap{position:relative;margin-top:8px}
.mon-video{width:100%;border-radius:8px;background:#0F1722;aspect-ratio:16/9;object-fit:cover}
.mon-note{margin-top:8px;color:#96A3B5;font-size:10px}
.mon-note.err{color:#D94B55}
.mon-qr{display:flex;flex-direction:column;align-items:center;gap:6px;margin-top:10px;padding:10px;border:1px solid #E6EBF2;border-radius:10px;background:#FBFCFE}
.mon-sub-video{display:block;width:100%;aspect-ratio:16/10;object-fit:cover;border-radius:8px;background:#0B1220}
.mon-qr canvas{width:150px;height:150px}
.mon-qr-tip{color:#96A3B5;font-size:10px}
.mon-btn{width:100%;height:32px;margin-top:10px;border:1px solid #C8D9F0;border-radius:7px;color:#2B7FFF;background:#fff;font-size:11px;font-weight:700;cursor:pointer}
.mask{position:fixed;inset:0;display:grid;place-items:center;background:rgba(23,35,63,.45);z-index:20}
.dialog{width:min(420px,calc(100% - 40px));padding:24px;border-radius:14px;background:#fff}
.dialog h3{margin:0 0 12px;color:#1A3C6E;font-size:17px}
.dialog p{margin:6px 0;color:#53647B;font-size:13px}
.dialog p strong{color:#D88725}
.warn{color:#D94B55 !important}
.dialog-actions{display:flex;justify-content:flex-end;gap:12px;margin-top:20px}
.face-dialog{text-align:center}
.face-count{margin:10px 0 4px;font-size:42px;font-weight:800;line-height:1;color:#2B7FFF}
.face-count.danger{color:#E5484D}
.face-hint{color:#96A3B5 !important;font-size:12px !important}
.ghost{height:36px;padding:0 18px;border:1px solid #D8E1ED;border-radius:8px;color:#647894;background:#fff;font-size:12px;cursor:pointer}
.solid{height:36px;padding:0 18px;border:0;border-radius:8px;color:#fff;background:#2B7FFF;font-size:12px;font-weight:700;cursor:pointer}
.solid:disabled{background:#C3CEDD;cursor:not-allowed}
.center{flex:1;display:grid;place-items:center;padding:60px 20px}
.center-card{max-width:460px;padding:40px 36px;border:1px solid #E6EBF2;border-radius:14px;background:#fff;text-align:center}
.center-card h2{margin:0 0 10px;color:#1A3C6E;font-size:19px}
.center-card p{margin:0 0 18px;color:#647894;font-size:13px}
.center-card a{display:inline-block;padding:9px 20px;border:1px solid #C8D9F0;border-radius:8px;color:#2B7FFF;font-size:12px;font-weight:700;text-decoration:none}
.done-icon{width:56px;height:56px;margin:0 auto 14px;display:grid;place-items:center;border-radius:50%;color:#20A36F;background:#E9F7F1;font-size:26px;font-weight:800}
.center-card.error h2{color:#D94B55}
.precheck-card{max-width:520px;text-align:left}
.precheck-sub{margin:0 0 14px !important;color:#647894;font-size:13px}
.precheck-video-wrap{margin:0 0 14px;border-radius:10px;overflow:hidden;background:#0F1722;aspect-ratio:16/9}
.precheck-video{width:100%;height:100%;object-fit:cover}
.precheck-list{list-style:none;display:flex;flex-direction:column;gap:8px;margin:0 0 14px;padding:0;color:#8A97AB;font-size:12px}
.precheck-list li{display:flex;align-items:center;gap:8px}
.precheck-list li i{width:18px;height:18px;display:grid;place-items:center;border-radius:50%;background:#EEF2F7;color:#8A97AB;font-style:normal;font-size:11px}
.precheck-list li.ok{color:#15803D}
.precheck-list li.ok i{background:#E7F8EE;color:#15803D}
.precheck-tip{margin:0 0 12px !important;font-size:12px}
.precheck-share{display:flex;align-items:center;gap:12px;margin:0 0 16px;flex-wrap:wrap}
.precheck-share .solid{background:#2B7FFF}
.precheck-hint{color:#96A3B5;font-size:11px}
.precheck-actions{display:flex;align-items:center;gap:16px}
.precheck-actions .solid:disabled{background:#C3CEDD;cursor:not-allowed}
.ghost-link{color:#728096;font-size:12px;text-decoration:none}
@media(max-width:960px){.body{grid-template-columns:1fr}.side{position:static}}
</style>
