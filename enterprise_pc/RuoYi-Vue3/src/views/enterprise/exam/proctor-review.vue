<script setup>
import { computed, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, RotateCw, FileCheck2, AlertTriangle, Video } from '@/views/enterprise/components/icons'
import MiniAvatar from '@/views/enterprise/components/MiniAvatar.vue'
import ToastMessage from '@/views/enterprise/components/ToastMessage.vue'
import { getExamResult, getExamRecording } from '@/api/exam'

const route = useRoute()
const router = useRouter()
const recordId = computed(() => route.query.recordId)
const toast = ref('')
function notify(m) { toast.value = m; setTimeout(() => { toast.value = '' }, 2400) }

const loading = ref(true)
const report = ref(null)
const error = ref('')

// 录制回放：status 为 null 未录制 / 0 录制中 / 1 已完成 / 2 异常；playUrl 为后端签名地址
const recording = ref({ loaded: false, status: null, playUrl: '', error: '', sizeText: '' })
const playError = ref(false)

function assetUrl(url) {
  if (!url) return ''
  return url.startsWith('http') ? url : import.meta.env.VITE_APP_BASE_API + url
}

async function loadRecording() {
  if (!recordId.value) return
  try {
    const res = await getExamRecording(recordId.value)
    const d = res.data || {}
    recording.value = {
      loaded: true,
      status: d.recordingStatus ?? null,
      playUrl: d.playUrl || '',
      error: d.recordingError || '',
      sizeText: d.recordingSizeText || ''
    }
    playError.value = false
  } catch (e) {
    recording.value = { loaded: true, status: null, playUrl: '', error: '', sizeText: '' }
  }
}

const TYPE_LABEL = { 1: '单选题', 2: '多选题', 3: '判断题', 4: '简答题', 5: '编程题', 6: '自定义题型' }
const PASS_LABEL = { 0: '未通过', 1: '通过', 2: '待终判' }
const VIOLATION_LABEL = { face: '人脸异常', screen: '屏幕共享中断', tab: '切屏', other: '其他' }
const typeLabel = (t, typeName) => Number(t) === 6 ? (typeName || '自定义题型') : (TYPE_LABEL[Number(t)] || t)

async function load() {
  if (!recordId.value) {
    loading.value = false
    error.value = '该考生缺考，没有考试记录'
    return
  }
  loading.value = true
  error.value = ''
  try {
    const res = await getExamResult(recordId.value)
    report.value = res.data || null
  } catch (e) {
    error.value = '考试详情加载失败'
  } finally {
    loading.value = false
  }
}

onMounted(() => {
  load()
  loadRecording()
})
</script>

<template>
  <div class="page review-page">
    <div class="page-heading">
      <div>
        <h1><FileCheck2 :size="20" /> 笔试详情 · {{ report?.candidateName || '已结束' }}</h1>
        <p>查看考试结果、违规记录与逐题作答；支持回放考试过程与屏幕共享内容</p>
      </div>
      <div class="head-ops">
        <button class="btn" @click="load"><RotateCw :size="15" />刷新</button>
        <button class="btn" @click="router.push('/enterprise/exam/proctor')"><ArrowLeft :size="15" />返回列表</button>
      </div>
    </div>

    <div v-if="loading" class="state-card">加载中...</div>
    <div v-else-if="error" class="state-card">{{ error }}</div>
    <template v-else-if="report">
      <section class="card block">
        <div class="who-row">
          <MiniAvatar :name="report.candidateName || '?'" :size="42" color="#2563eb" />
          <div class="who">
            <b>{{ report.candidateName }}</b>
            <small>{{ report.positionTitle }} · {{ report.paperName }}</small>
          </div>
          <span :class="['tag', report.passStatus === 1 ? 'green' : report.passStatus === 0 ? 'red' : 'gray']">
            {{ PASS_LABEL[report.passStatus] || '未判分' }}
          </span>
        </div>
        <div class="info-grid">
          <div><label>交卷时间</label><b>{{ report.submitAt || '—' }}</b></div>
          <div><label>客观题得分</label><b>{{ report.objectiveScore ?? '—' }}</b></div>
          <div><label>主观题得分</label><b>{{ report.subjectiveScore ?? '—' }}</b></div>
          <div><label>总分 / 阈值</label><b>{{ report.totalScore ?? '—' }} / {{ report.passThreshold ?? '—' }}</b></div>
          <div><label>试卷总分</label><b>{{ report.paperTotalScore ?? '—' }}</b></div>
          <div><label>违规次数</label><b :class="{ danger: (report.violations || []).length }">{{ (report.violations || []).length }}</b></div>
        </div>
      </section>

      <section class="card block">
        <div class="block-title"><AlertTriangle :size="16" />违规记录</div>
        <div v-if="(report.violations || []).length" class="violation-list">
          <div v-for="v in report.violations" :key="v.id" class="violation-item">
            <span class="tag red">{{ VIOLATION_LABEL[v.type] || v.type }}</span>
            <span>{{ v.createdAt }}</span>
            <small>持续 {{ v.seconds }} 秒</small>
          </div>
        </div>
        <p v-else class="tip">本场考试无违规记录</p>
      </section>

      <section class="card block">
        <div class="block-title">
          <Video :size="16" />录制回放
          <span v-if="recording.status === 1 && recording.sizeText" class="rec-meta">{{ recording.sizeText }}</span>
        </div>
        <div v-if="recording.status === 1 && recording.playUrl && !playError" class="rec-player">
          <video class="rec-video" :src="assetUrl(recording.playUrl)" controls preload="metadata" @error="playError = true"></video>
        </div>
        <p v-else-if="recording.status === 1 && playError" class="tip warn-tip">录制文件加载失败（可能已过期或尚未就绪），请稍后刷新重试。</p>
        <p v-else-if="recording.status === 0" class="tip">本场考试正在录制中，结束后可回放。</p>
        <p v-else-if="recording.status === 2" class="tip warn-tip">录制异常：{{ recording.error || '录制过程出现异常，暂无回放文件' }}</p>
        <p v-else class="tip">本场考试暂无录制文件（可能未开考、缺考或录制未开启）。</p>
      </section>

      <section class="card block">
        <div class="block-title"><FileCheck2 :size="16" />逐题作答（{{ (report.answers || []).length }} 题）</div>
        <div class="qa-list">
          <div v-for="(a, i) in report.answers || []" :key="a.eanId" class="qa-item">
            <div class="qa-head">
              <span class="qa-no">第 {{ i + 1 }} 题</span>
              <span class="chip">{{ typeLabel(a.type, a.typeName) }}</span>
              <span class="qa-score">{{ a.score == null ? '—' : a.score }} / {{ a.maxScore }} 分</span>
            </div>
            <div class="qa-content">{{ a.content || '（题干缺失）' }}</div>
            <div class="qa-answer">
              <label>候选人作答</label>
              <pre>{{ a.answerText || a.answer || '（未作答）' }}</pre>
            </div>
          </div>
        </div>
        <p v-if="!(report.answers || []).length" class="tip">本场考试没有作答记录</p>
      </section>
    </template>
    <div v-else class="state-card">暂无考试数据</div>

    <ToastMessage :message="toast" />
  </div>
</template>

<style scoped>
.review-page{padding-bottom:30px;display:flex;flex-direction:column;gap:14px}
.page-heading{display:flex;justify-content:space-between;align-items:flex-end;gap:16px}
.page-heading h1{font-size:22px;display:flex;align-items:center;gap:8px}
.page-heading p{font-size:12px;color:var(--muted);margin-top:5px}
.head-ops{display:flex;gap:8px}
.state-card{background:var(--card,#fff);border:1px solid var(--line);border-radius:14px;padding:64px 20px;text-align:center;color:var(--subtle);font-size:13px}
.block{padding:16px 18px}
.block-title{display:flex;align-items:center;gap:7px;font-size:14px;font-weight:700;color:#1a3c6e;margin-bottom:12px}
.who-row{display:flex;align-items:center;gap:12px;margin-bottom:14px}
.who{flex:1;display:flex;flex-direction:column;gap:3px}
.who b{font-size:15px;color:#1a3c6e}
.who small{font-size:12px;color:var(--subtle)}
.tag{display:inline-flex;align-items:center;height:22px;padding:0 9px;border-radius:20px;font-size:11px;font-weight:600}
.tag.green{background:#e6f8ef;color:#1f9d63}
.tag.red{background:#fdeaea;color:#c0392b}
.tag.gray{background:#eef1f6;color:#78879c}
.info-grid{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}
.info-grid>div{background:#f7f9fc;border:1px solid var(--line);border-radius:10px;padding:10px 12px;display:flex;flex-direction:column;gap:4px}
.info-grid label{font-size:10.5px;color:var(--subtle)}
.info-grid b{font-size:13px;color:#1a3c6e}
.info-grid b.danger{color:var(--red)}
.violation-list{display:flex;flex-direction:column;gap:8px}
.violation-item{display:flex;align-items:center;gap:10px;font-size:12px;color:#4a5c74;border-bottom:1px dashed var(--line);padding-bottom:7px}
.violation-item small{color:var(--subtle)}
.qa-list{display:flex;flex-direction:column;gap:12px}
.qa-item{border:1px solid var(--line);border-radius:10px;padding:12px 13px;display:flex;flex-direction:column;gap:8px}
.qa-head{display:flex;align-items:center;gap:10px;font-size:12px;color:var(--subtle)}
.qa-no{font-weight:600;color:#1a3c6e}
.qa-score{margin-left:auto;font-weight:600;color:#2563eb}
.chip{display:inline-flex;align-items:center;height:20px;padding:0 8px;border-radius:6px;background:#eef2f8;color:#5a6c88;font-size:11px}
.qa-content{font-size:13px;color:#2c3e57;line-height:1.65}
.qa-answer label{font-size:11px;color:var(--subtle);display:block;margin-bottom:4px}
.qa-answer pre{margin:0;background:#f7f9fc;border:1px solid var(--line);border-radius:8px;padding:9px 11px;font-size:12px;color:#3c4e66;white-space:pre-wrap;word-break:break-word}
.rec-player{width:100%;border-radius:12px;overflow:hidden;background:#0b0f18}
.rec-video{width:100%;max-height:520px;display:block;background:#0b0f18}
.rec-meta{margin-left:auto;font-size:11px;font-weight:500;color:var(--subtle)}
.warn-tip{color:#c0392b}
.tip{margin:0;font-size:11.5px;color:var(--subtle);line-height:1.7}
@media(max-width:1100px){.info-grid{grid-template-columns:repeat(2,1fr)}}
@media(max-width:760px){.page-heading{flex-direction:column;align-items:flex-start}.info-grid{grid-template-columns:1fr}}
</style>
