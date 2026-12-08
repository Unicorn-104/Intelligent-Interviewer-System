<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { Search, RotateCw, ShieldCheck, Clock3, FileText, AlertTriangle, CheckCircle2 } from '@/views/enterprise/components/icons'
import MiniAvatar from '@/views/enterprise/components/MiniAvatar.vue'
import ToastMessage from '@/views/enterprise/components/ToastMessage.vue'
import { listMonitorOverview } from '@/api/exam'

const router = useRouter()
const toast = ref('')
function notify(m) { toast.value = m; setTimeout(() => { toast.value = '' }, 2400) }

const tabs = [
  { key: 'all', label: '全部' },
  { key: 'pending', label: '未开始' },
  { key: 'ongoing', label: '进行中' },
  { key: 'finished', label: '已结束' },
  { key: 'cancelled', label: '已取消' }
]
const activeTab = ref('all')
const keyword = ref('')
const rows = ref([])
const total = ref(0)
const pageNum = ref(1)
const pageSize = 20
const loading = ref(false)
const error = ref('')

const pageCount = computed(() => Math.max(1, Math.ceil(total.value / pageSize)))
const hasOngoing = computed(() => rows.value.some(r => r.examState === 'ongoing'))

const stateText = { pending: '未开始', ongoing: '进行中', finished: '已结束', cancelled: '已取消' }
const recordingText = { 0: '录制中', 1: '已完成', 2: '录制异常' }

function cardState(row) {
  if (row.examState === 'finished' && Number(row.recordStatus) === 3) return '缺考'
  if (row.examState === 'ongoing' && row.overdue) return '超时未交'
  return stateText[row.examState] || '未知'
}

async function load(silent = false) {
  if (!silent) loading.value = true
  error.value = ''
  try {
    const res = await listMonitorOverview({
      examState: activeTab.value,
      keyword: keyword.value.trim() || undefined,
      pageNum: pageNum.value,
      pageSize
    })
    rows.value = res.rows || []
    total.value = Number(res.total || 0)
  } catch (e) {
    error.value = '监考列表加载失败，请稍后重试'
    if (!silent) rows.value = []
  } finally {
    loading.value = false
  }
}

function search() {
  pageNum.value = 1
  load()
}

function switchTab(key) {
  if (activeTab.value === key) return
  activeTab.value = key
  pageNum.value = 1
  load()
}

function prevPage() {
  if (pageNum.value <= 1) return
  pageNum.value -= 1
  load()
}

function nextPage() {
  if (pageNum.value >= pageCount.value) return
  pageNum.value += 1
  load()
}

function openCard(row) {
  if (row.examState === 'cancelled') return
  if (row.examState === 'pending') {
    router.push({
      path: '/enterprise/exam/proctor/preview',
      query: { talId: row.talId, scheduleId: row.scheduleId, applicationId: row.applicationId }
    })
    return
  }
  if (row.examState === 'ongoing') {
    if (!row.recordId) return notify('该考生尚未生成考试记录')
    router.push({
      path: '/enterprise/exam/proctor/room',
      query: { recordId: row.recordId, talId: row.talId, scheduleId: row.scheduleId }
    })
    return
  }
  router.push({
    path: '/enterprise/exam/proctor/review',
    query: { recordId: row.recordId, scheduleId: row.scheduleId, talId: row.talId }
  })
}

let timer = null
function schedule() {
  if (timer) clearTimeout(timer)
  timer = setTimeout(async () => {
    if (!document.hidden) await load(true)
    schedule()
  }, hasOngoing.value ? 8000 : 60000)
}

function onVisibility() {
  if (!document.hidden) load(true)
}

watch([activeTab, pageNum], schedule)

onMounted(() => {
  load()
  schedule()
  document.addEventListener('visibilitychange', onVisibility)
})

onBeforeUnmount(() => {
  if (timer) clearTimeout(timer)
  document.removeEventListener('visibilitychange', onVisibility)
})
</script>

<template>
  <div class="page proctor-page">
    <div class="page-heading">
      <div>
        <h1><ShieldCheck :size="20" /> 监考监控</h1>
        <p>全部笔试按「考生 × 场次」展示，进行中优先；点击卡片进入对应详情</p>
      </div>
      <div class="head-ops">
        <div class="search">
          <Search :size="15" />
          <input v-model="keyword" placeholder="考生 / 岗位 / 试卷" @keyup.enter="search" />
        </div>
        <button class="btn" @click="load()"><RotateCw :size="15" />刷新</button>
      </div>
    </div>

    <div class="tabs">
      <button v-for="tab in tabs" :key="tab.key" :class="['tab-btn', { on: activeTab === tab.key }]" @click="switchTab(tab.key)">
        {{ tab.label }}
      </button>
    </div>

    <div v-if="loading" class="state-card">加载中...</div>
    <div v-else-if="error" class="state-card error">
      <span>{{ error }}</span>
      <button class="btn" @click="load()">重新加载</button>
    </div>
    <div v-else-if="!rows.length" class="state-card">
      {{ keyword ? '没有匹配的笔试记录' : '当前没有笔试记录' }}
    </div>
    <div v-else class="card-grid">
      <article
        v-for="row in rows"
        :key="row.assignmentId"
        :class="['exam-card', row.examState, { clickable: row.examState !== 'cancelled' }]"
        @click="openCard(row)"
      >
        <header>
          <MiniAvatar :name="row.candidateName || '?'" :size="38" color="#2563eb" />
          <div class="who">
            <b>{{ row.candidateName || '未知考生' }}</b>
            <small>{{ row.positionTitle || '—' }}</small>
          </div>
          <span :class="['state-tag', row.examState]">{{ cardState(row) }}</span>
        </header>

        <div class="meta">
          <div><FileText :size="13" /><span>{{ row.paperName || '—' }}</span></div>
          <div><Clock3 :size="13" /><span>{{ row.startAt || '--' }} ~ {{ row.deadlineAt || '--' }}</span></div>
        </div>

        <div class="chips">
          <span v-if="Number(row.forceDualCamera) === 1" class="chip warn">强制双机位</span>
          <span v-if="row.subOnline" class="chip on">副机位在线</span>
          <span v-if="row.screenShareOnline" class="chip on">共享中</span>
          <span v-if="row.recordingStatus != null" class="chip">{{ recordingText[row.recordingStatus] || '录制' }}</span>
          <span v-if="Number(row.violationCount) > 0" class="chip danger"><AlertTriangle :size="12" />违规 {{ row.violationCount }}</span>
        </div>

        <footer>
          <span v-if="row.examState === 'finished' && row.score != null" class="score">得分 {{ row.score }}</span>
          <span v-else-if="row.examState === 'finished'" class="muted">无成绩</span>
          <span v-else class="muted">{{ row.examState === 'ongoing' ? '实时监考' : row.examState === 'pending' ? '查看考试信息' : '场次已取消' }}</span>
          <span v-if="row.examState !== 'cancelled'" class="enter">进入 <CheckCircle2 :size="13" /></span>
        </footer>
      </article>
    </div>

    <div v-if="!loading && !error && total > pageSize" class="pager">
      <button class="btn" :disabled="pageNum <= 1" @click="prevPage">上一页</button>
      <span>{{ pageNum }} / {{ pageCount }} · 共 {{ total }} 条</span>
      <button class="btn" :disabled="pageNum >= pageCount" @click="nextPage">下一页</button>
    </div>

    <ToastMessage :message="toast" />
  </div>
</template>

<style scoped>
.proctor-page{padding-bottom:30px}
.page-heading{display:flex;justify-content:space-between;align-items:flex-end;gap:16px;margin-bottom:16px}
.page-heading h1{font-size:22px;display:flex;align-items:center;gap:8px}
.page-heading p{font-size:12px;color:var(--muted);margin-top:5px}
.head-ops{display:flex;gap:8px;align-items:center}
.search{display:flex;align-items:center;gap:7px;background:#fff;border:1px solid var(--line);border-radius:9px;padding:0 10px;height:34px;color:var(--subtle)}
.search input{border:0;outline:0;background:transparent;font-size:13px;width:180px;color:inherit}
.tabs{display:flex;gap:6px;background:#eef3fa;padding:5px;border-radius:11px;margin-bottom:16px;width:max-content}
.tab-btn{border:0;background:transparent;height:32px;padding:0 16px;border-radius:8px;font-size:13px;font-weight:600;color:#5a6c88;cursor:pointer}
.tab-btn.on{background:#fff;color:#1a3c6e;box-shadow:0 1px 4px rgba(26,60,110,.12)}
.state-card{background:var(--card,#fff);border:1px solid var(--line);border-radius:14px;padding:64px 20px;text-align:center;color:var(--subtle);font-size:13px}
.state-card.error{display:flex;flex-direction:column;align-items:center;gap:14px;color:var(--red)}
.card-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(320px,1fr));gap:14px}
.exam-card{background:var(--card,#fff);border:1px solid var(--line);border-radius:14px;padding:14px 15px;display:flex;flex-direction:column;gap:11px;transition:.16s}
.exam-card.clickable{cursor:pointer}
.exam-card.clickable:hover{border-color:#9db8de;box-shadow:0 6px 18px rgba(26,60,110,.1);transform:translateY(-1px)}
.exam-card.ongoing{border-left:3px solid #2563eb}
.exam-card.pending{border-left:3px solid #f0a020}
.exam-card.finished{border-left:3px solid #3dd68c}
.exam-card.cancelled{opacity:.72;border-left:3px solid #9aa7b8}
.exam-card header{display:flex;align-items:center;gap:10px}
.who{flex:1;min-width:0;display:flex;flex-direction:column;gap:2px}
.who b{font-size:14px;color:#1a3c6e}
.who small{font-size:11.5px;color:var(--subtle);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.state-tag{display:inline-flex;align-items:center;height:22px;padding:0 9px;border-radius:20px;font-size:11px;font-weight:600;flex:none}
.state-tag.pending{background:#fff4df;color:#b97600}
.state-tag.ongoing{background:#e8f0ff;color:#2563eb}
.state-tag.finished{background:#e6f8ef;color:#1f9d63}
.state-tag.cancelled{background:#eef1f6;color:#78879c}
.meta{display:flex;flex-direction:column;gap:6px;font-size:12px;color:#4a5c74}
.meta>div{display:flex;align-items:center;gap:6px}
.meta span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.chips{display:flex;flex-wrap:wrap;gap:6px;min-height:20px}
.chip{display:inline-flex;align-items:center;gap:4px;height:20px;padding:0 8px;border-radius:6px;background:#eef2f8;color:#5a6c88;font-size:11px}
.chip.on{background:#e6f8ef;color:#1f9d63}
.chip.warn{background:#fff4df;color:#b97600}
.chip.danger{background:#fdeaea;color:#c0392b}
.exam-card footer{display:flex;justify-content:space-between;align-items:center;border-top:1px dashed var(--line);padding-top:10px;font-size:12px}
.score{color:#1f9d63;font-weight:600}
.muted{color:var(--subtle)}
.enter{display:inline-flex;align-items:center;gap:4px;color:#2563eb;font-weight:600}
.pager{display:flex;align-items:center;justify-content:center;gap:14px;margin-top:20px;font-size:12px;color:var(--subtle)}
.pager .btn:disabled{opacity:.5;cursor:not-allowed}
@media(max-width:760px){.page-heading{flex-direction:column;align-items:flex-start}.card-grid{grid-template-columns:1fr}}
</style>
