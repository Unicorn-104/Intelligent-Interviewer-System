<script setup>
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, CalendarDays, FileText, UserRound, RotateCw } from '@/views/enterprise/components/icons'
import BaseModal from '@/views/enterprise/components/BaseModal.vue'
import ToastMessage from '@/views/enterprise/components/ToastMessage.vue'
import { getSchedule, getPaper } from '@/api/exam'
import { getTalentDetail, getTalentResume } from '@/api/talent'

const route = useRoute()
const router = useRouter()
const talId = route.query.talId
const scheduleId = route.query.scheduleId
const toast = ref('')
function notify(m) { toast.value = m; setTimeout(() => { toast.value = '' }, 2400) }

const loading = ref(true)
const schedule = ref(null)
const paper = ref(null)
const talent = ref(null)
const resume = ref(null)
const resumeOpen = ref(false)

const TYPE_LABEL = { 1: '单选题', 2: '多选题', 3: '判断题', 4: '简答题', 5: '编程题', 6: '自定义题型' }

function typeDistribution() {
  const counter = {}
  ;(paper.value?.questions || []).forEach(q => {
    const label = Number(q.type) === 6 ? (q.typeName || '自定义题型') : (TYPE_LABEL[Number(q.type)] || '其他')
    counter[label] = (counter[label] || 0) + 1
  })
  return Object.entries(counter).map(([label, count]) => ({ label, count }))
}

async function load() {
  loading.value = true
  try {
    const [scheduleRes, talentRes, resumeRes] = await Promise.all([
      getSchedule(scheduleId),
      getTalentDetail(talId).catch(() => null),
      getTalentResume(talId).catch(() => null)
    ])
    schedule.value = scheduleRes.data || null
    talent.value = talentRes?.data || null
    resume.value = resumeRes?.data || null
    if (schedule.value?.paperId) {
      const paperRes = await getPaper(schedule.value.paperId).catch(() => null)
      paper.value = paperRes?.data || null
    }
  } catch (e) {
    notify('考试信息加载失败')
  } finally {
    loading.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="page preview-page">
    <div class="page-heading">
      <div>
        <h1><CalendarDays :size="20" /> 笔试详情 · {{ talent?.name || '未开始' }}</h1>
        <p>该场次尚未开始，以下为考试、试卷与考生信息（只读）</p>
      </div>
      <div class="head-ops">
        <button class="btn" @click="load"><RotateCw :size="15" />刷新</button>
        <button class="btn" @click="router.push('/enterprise/exam/proctor')"><ArrowLeft :size="15" />返回列表</button>
      </div>
    </div>

    <div v-if="loading" class="state-card">加载中...</div>
    <div v-else-if="!schedule" class="state-card">考试安排不存在或无权访问</div>
    <template v-else>
      <section class="card block">
        <div class="block-title"><FileText :size="16" />考试信息</div>
        <div class="info-grid">
          <div><label>应聘岗位</label><b>{{ schedule.positionTitle || '—' }}</b></div>
          <div><label>考试时间</label><b>{{ schedule.startAt || '--' }} ~ {{ schedule.endAt || '--' }}</b></div>
          <div><label>答卷时长</label><b>{{ schedule.durationMin || '—' }} 分钟</b></div>
          <div><label>最大次数</label><b>{{ schedule.maxAttempts ?? '—' }} 次</b></div>
          <div><label>及格线</label><b>{{ schedule.passThreshold ?? '—' }}</b></div>
          <div><label>双机位</label><b :class="{ danger: Number(schedule.forceDualCamera) === 1 }">{{ Number(schedule.forceDualCamera) === 1 ? '强制开启' : '不强制' }}</b></div>
        </div>
      </section>

      <section class="card block">
        <div class="block-title"><FileText :size="16" />试卷信息</div>
        <div class="info-grid">
          <div><label>试卷名称</label><b>{{ schedule.paperName || '—' }}</b></div>
          <div><label>总分</label><b>{{ schedule.totalScore ?? paper?.totalScore ?? '—' }}</b></div>
          <div><label>题目数量</label><b>{{ (paper?.questions || []).length }} 题</b></div>
          <div><label>试卷时长</label><b>{{ schedule.durationMin || '—' }} 分钟</b></div>
        </div>
        <div v-if="typeDistribution().length" class="type-row">
          <span class="type-label">题型分布</span>
          <span v-for="item in typeDistribution()" :key="item.label" class="chip">{{ item.label }} × {{ item.count }}</span>
        </div>
        <p class="tip">仅展示试卷概要，不展示题目内容与答案。</p>
      </section>

      <section class="card block">
        <div class="block-title"><UserRound :size="16" />考生信息</div>
        <div class="info-grid">
          <div><label>姓名</label><b>{{ talent?.name || '—' }}</b></div>
          <div><label>手机号</label><b>{{ talent?.phone || '—' }}</b></div>
          <div><label>邮箱</label><b>{{ talent?.email || '—' }}</b></div>
          <div><label>简历文件</label><b>{{ talent?.resumeName || resume?.resumeName || '—' }}</b></div>
          <div><label>求职方向</label><b>{{ talent?.jobDirection || '—' }}</b></div>
          <div><label>简历完整度</label><b>{{ resume?.integrity != null ? resume.integrity + '%' : '—' }}</b></div>
        </div>
        <div class="resume-row">
          <span class="type-label">简历摘要</span>
          <span class="chip">教育 {{ (resume?.educationList || []).length }} 段</span>
          <span class="chip">工作 {{ (resume?.workList || []).length }} 段</span>
          <span class="chip">项目 {{ (resume?.projectList || []).length }} 个</span>
          <span v-for="skill in resume?.skills || []" :key="skill.name" class="chip">{{ skill.name }}</span>
          <button class="btn slim" :disabled="!resume" @click="resumeOpen = true">查看简历详情</button>
        </div>
      </section>
    </template>

    <BaseModal v-if="resumeOpen" title="简历详情" width="560px" @close="resumeOpen = false">
      <div class="resume-body">
        <section>
          <b>教育经历</b>
          <div v-for="(edu, i) in resume?.educationList || []" :key="'edu' + i" class="resume-item">
            <span>{{ edu.school }} · {{ edu.major }} · {{ edu.degree }}</span>
            <small>{{ edu.startDate || '—' }} ~ {{ edu.endDate || '—' }}</small>
          </div>
          <p v-if="!resume?.educationList?.length" class="tip">暂无教育经历</p>
        </section>
        <section>
          <b>工作经历</b>
          <div v-for="(work, i) in resume?.workList || []" :key="'work' + i" class="resume-item">
            <span>{{ work.company }} · {{ work.position }}</span>
            <small>{{ work.startDate || '—' }} ~ {{ work.endDate || '—' }}</small>
            <p v-if="work.summary">{{ work.summary }}</p>
          </div>
          <p v-if="!resume?.workList?.length" class="tip">暂无工作经历</p>
        </section>
        <section>
          <b>项目经历</b>
          <div v-for="(prj, i) in resume?.projectList || []" :key="'prj' + i" class="resume-item">
            <span>{{ prj.name }}<template v-if="prj.role"> · {{ prj.role }}</template></span>
            <small>{{ prj.techStack || '—' }}</small>
            <p v-if="prj.summary">{{ prj.summary }}</p>
          </div>
          <p v-if="!resume?.projectList?.length" class="tip">暂无项目经历</p>
        </section>
      </div>
      <template #footer><button class="btn primary" @click="resumeOpen = false">关闭</button></template>
    </BaseModal>

    <ToastMessage :message="toast" />
  </div>
</template>

<style scoped>
.preview-page{padding-bottom:30px;display:flex;flex-direction:column;gap:14px}
.page-heading{display:flex;justify-content:space-between;align-items:flex-end;gap:16px}
.page-heading h1{font-size:22px;display:flex;align-items:center;gap:8px}
.page-heading p{font-size:12px;color:var(--muted);margin-top:5px}
.head-ops{display:flex;gap:8px}
.state-card{background:var(--card,#fff);border:1px solid var(--line);border-radius:14px;padding:64px 20px;text-align:center;color:var(--subtle);font-size:13px}
.block{padding:16px 18px}
.block-title{display:flex;align-items:center;gap:7px;font-size:14px;font-weight:700;color:#1a3c6e;margin-bottom:13px}
.info-grid{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}
.info-grid>div{background:#f7f9fc;border:1px solid var(--line);border-radius:10px;padding:10px 12px;display:flex;flex-direction:column;gap:4px}
.info-grid label{font-size:10.5px;color:var(--subtle)}
.info-grid b{font-size:13px;color:#1a3c6e;font-weight:600;word-break:break-all}
.info-grid b.danger{color:var(--red)}
.type-row,.resume-row{display:flex;flex-wrap:wrap;align-items:center;gap:7px;margin-top:12px}
.type-label{font-size:11.5px;color:var(--subtle);margin-right:2px}
.chip{display:inline-flex;align-items:center;height:21px;padding:0 9px;border-radius:6px;background:#eef2f8;color:#5a6c88;font-size:11px}
.btn.slim{height:26px;padding:0 10px;font-size:11.5px}
.tip{margin:10px 0 0;font-size:11.5px;color:var(--subtle)}
.resume-body{display:flex;flex-direction:column;gap:16px;max-height:58vh;overflow:auto}
.resume-body b{font-size:13px;color:#1a3c6e}
.resume-item{border-bottom:1px dashed var(--line);padding:8px 0;display:flex;flex-direction:column;gap:3px;font-size:12.5px;color:#3c4e66}
.resume-item small{color:var(--subtle);font-size:11px}
.resume-item p{margin:4px 0 0;font-size:12px;color:#5a6c88;line-height:1.6}
@media(max-width:1100px){.info-grid{grid-template-columns:repeat(2,1fr)}}
@media(max-width:760px){.page-heading{flex-direction:column;align-items:flex-start}.info-grid{grid-template-columns:1fr}}
</style>
