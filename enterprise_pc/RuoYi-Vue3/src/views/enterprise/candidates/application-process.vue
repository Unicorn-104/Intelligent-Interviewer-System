<script setup>
import { computed, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, CheckCircle2, Clock3, CircleX, FileText, History } from '@/views/enterprise/components/icons'
import BaseModal from '@/views/enterprise/components/BaseModal.vue'
import ToastMessage from '@/views/enterprise/components/ToastMessage.vue'
import { getApplicationProcess } from '@/api/talent'
import { sendOffer } from '@/api/offer'

const route = useRoute()
const router = useRouter()
const toast = ref('')
const loading = ref(true)
const failed = ref(false)
const data = ref(null)
const activeItem = ref(null)

const applicationId = computed(() => route.params.applicationId)
const items = computed(() => data.value?.items || [])
const progress = computed(() => data.value?.progress || {})
const gate = computed(() => data.value?.gate || {})
const offer = computed(() => data.value?.offer || {})
const nodes = computed(() => data.value?.nodes || [])

const OFFER_STATUS = {
  4: ['草稿', 'idle'], 5: ['审批中', 'warn'], 0: ['已发送', 'ok'],
  1: ['已接受', 'ok'], 2: ['已拒绝', 'bad'], 3: ['已过期', 'idle'], 6: ['已撤回', 'idle']
}
const offerInfo = computed(() => OFFER_STATUS[offer.value.status] || ['未创建', 'idle'])
const canSend = computed(() => gate.value.allowed === true && offer.value.status === 4 && offer.value.offerId != null)
const sendDisabledReason = computed(() => {
  if (gate.value.allowed === true) {
    if (offer.value.offerId == null) return '尚未创建 Offer 草稿，请先前往 Offer 管理创建'
    if (offer.value.status !== 4) return `Offer 当前为「${offerInfo.value[0]}」，仅草稿可发送`
    return ''
  }
  return gate.value.message || '阶段尚未全部通过'
})

const statusTone = (status) => status === 'PASSED' ? 'ok' : status === 'FAILED' ? 'bad' : 'idle'

const itemNodes = computed(() => {
  const stageId = activeItem.value?.stageId
  return stageId == null ? [] : nodes.value.filter(n => n.stageId === stageId)
})

function notify(v) { toast.value = v; setTimeout(() => { toast.value = '' }, 2200) }

async function load() {
  loading.value = true
  failed.value = false
  try {
    const res = await getApplicationProcess(applicationId.value)
    data.value = res.data || null
    failed.value = !data.value
  } catch (e) {
    failed.value = true
  } finally {
    loading.value = false
  }
}

async function handleSend() {
  if (!canSend.value) return notify(sendDisabledReason.value)
  try {
    const res = await sendOffer(offer.value.offerId)
    notify(res.data?.message || res.msg || 'Offer 已发送')
    await load()
  } catch (e) { /* 拦截器已提示 */ }
}

onMounted(load)
</script>

<template>
  <div class="page process-page">
    <button class="back" @click="router.push('/enterprise/candidates')"><ArrowLeft :size="15"/>返回候选人列表</button>

    <div v-if="loading" class="card state-card">正在加载阶段通过情况…</div>

    <div v-else-if="failed || !data" class="card state-card empty">
      <FileText :size="28"/>
      <b>投递不存在或无权访问</b>
      <p>该投递可能已被删除或不属于当前企业。</p>
      <button class="btn" @click="router.push('/enterprise/candidates')">返回候选人列表</button>
    </div>

    <template v-else>
      <section class="card candidate-head">
        <div>
          <h1>
            {{ data.candidateName || '未知候选人' }}
            <span class="pill" :class="data.appStatus === 5 ? 'bad' : data.appStatus === 2 ? 'ok' : 'idle'">
              {{ data.appStatusLabel || '未知状态' }}
            </span>
          </h1>
          <p>
            {{ data.positionTitle || '—' }}
            <template v-if="data.positionCity"> · {{ data.positionCity }}</template>
            · 投递编号 APP-{{ data.applicationId }}
            <template v-if="data.templateName"> · {{ data.templateName }}{{ data.templateVersion ? ' ' + data.templateVersion : '' }}</template>
          </p>
        </div>
        <div class="head-actions">
          <button class="btn" @click="router.push(`/enterprise/candidates/${data.talentId}/process`)"><FileText :size="15"/>候选人档案</button>
          <button class="btn primary" :disabled="!canSend" :title="sendDisabledReason" @click="handleSend">发送 Offer</button>
        </div>
      </section>

      <section class="card stepper-card">
        <div class="stepper">
          <div v-for="(item, index) in items" :key="item.key || item.stageId || index" class="step" :class="statusTone(item.status)">
            <span class="dot">
              <CheckCircle2 v-if="item.status === 'PASSED'" :size="14"/>
              <CircleX v-else-if="item.status === 'FAILED'" :size="14"/>
              <Clock3 v-else :size="13"/>
            </span>
            <b>{{ item.name }}</b>
            <small>
              <template v-if="item.score != null">{{ item.score }} / {{ item.passScore }}</template>
              <template v-else>通过分 {{ item.passScore }}</template>
            </small>
          </div>
        </div>
      </section>

      <div class="process-grid">
        <section class="card list-card">
          <header>
            <div>
              <h2>阶段通过情况</h2>
              <p>AI 初筛与每个流程阶段各自按通过分独立判定，互不加权</p>
            </div>
            <span class="pill idle">{{ progress.passedCount ?? 0 }} / {{ progress.totalStages ?? 0 }} 已通过</span>
          </header>

          <div v-if="!items.length" class="timeline-empty">
            <Clock3 :size="22"/>
            <b>该岗位未配置招聘流程阶段</b>
            <p>请先在「招聘流程配置」中为岗位添加笔试、面试或实操阶段。</p>
          </div>

          <div v-else class="item-list">
            <article
              v-for="item in items"
              :key="item.key || item.stageId"
              class="item-card"
              :class="statusTone(item.status)"
              @click="activeItem = item"
            >
              <div class="item-main">
                <div class="item-title">
                  <h3>{{ item.name }}</h3>
                  <span class="pill" :class="statusTone(item.status)">{{ item.statusLabel }}</span>
                  <span v-if="item.categoryLabel" class="tag">{{ item.categoryLabel }}</span>
                </div>
                <p>
                  <template v-if="item.score != null">得分 {{ item.score }} / 通过分 {{ item.passScore }}</template>
                  <template v-else>通过分 {{ item.passScore }}，尚未出分</template>
                  <template v-if="item.endAt"> · {{ item.endAt }}</template>
                  <template v-if="item.attempts"> · 第 {{ item.attempts }} 次尝试</template>
                </p>
              </div>
              <span class="item-link">明细</span>
            </article>
          </div>
        </section>

        <aside class="right-stack">
          <section class="card overview-card">
            <div class="section-title"><span>阶段通过概览</span><History :size="16"/></div>
            <div class="overview-row"><span>已判定</span><b>{{ progress.passedCount ?? 0 }} / {{ progress.totalStages ?? 0 }}</b></div>
            <div class="overview-row"><span>当前阶段</span><b>{{ progress.currentStageName || '—' }}</b></div>
            <div v-if="progress.currentScore != null" class="overview-row">
              <span>当前得分</span><b>{{ progress.currentScore }} / {{ progress.currentPassScore }}</b>
            </div>
            <div v-if="progress.eliminated" class="alert bad">
              <b>已淘汰</b>
              <p>{{ progress.eliminatedStage || '招聘流程' }}未达到通过分</p>
            </div>
            <div v-else-if="gate.failedStages?.length" class="alert bad">
              <b>存在未通过阶段</b>
              <p>{{ gate.failedStages.map(s => s.name).join('、') }}</p>
            </div>
            <div v-else-if="gate.pendingStages?.length" class="alert warn">
              <b>待进行阶段</b>
              <p>{{ gate.pendingStages.map(s => s.name).join('、') }}</p>
            </div>
            <div v-else-if="gate.completed" class="alert ok">
              <b>阶段已全部通过</b>
              <p>可以发送 Offer</p>
            </div>
          </section>

          <section class="card offer-card">
            <div class="section-title"><span>Offer</span><span class="pill" :class="offerInfo[1]">{{ offerInfo[0] }}</span></div>
            <p class="offer-hint">{{ sendDisabledReason || '满足条件后可直接发送录用意向书' }}</p>
            <button class="btn primary block" :disabled="!canSend" @click="handleSend">发送 Offer</button>
          </section>
        </aside>
      </div>
    </template>

    <BaseModal v-if="activeItem" :title="`${activeItem.name} · 阶段明细`" width="560px" @close="activeItem = null">
      <div class="detail-body">
        <div class="detail-summary">
          <span class="pill" :class="statusTone(activeItem.status)">{{ activeItem.statusLabel }}</span>
          <span v-if="activeItem.score != null">得分 {{ activeItem.score }} / 通过分 {{ activeItem.passScore }}</span>
          <span v-else>通过分 {{ activeItem.passScore }}，尚未出分</span>
        </div>
        <p v-if="activeItem.resultNote" class="detail-note">{{ activeItem.resultNote }}</p>
        <div v-if="itemNodes.length" class="node-list">
          <div v-for="node in itemNodes" :key="node.nodeId" class="node-row">
            <span class="node-round">第 {{ node.round || 1 }} 次</span>
            <div>
              <b>{{ node.nodeName || '阶段节点' }}</b>
              <small>
                {{ node.startAt || '—' }}<template v-if="node.endAt"> ~ {{ node.endAt }}</template>
                · {{ node.result === 1 ? '通过' : node.result === 2 ? '未通过' : '进行中' }}
              </small>
              <p v-if="node.resultNote">{{ node.resultNote }}</p>
            </div>
          </div>
        </div>
        <p v-else class="detail-empty">暂无该阶段的流程节点记录</p>
      </div>
      <template #footer><button class="btn primary" @click="activeItem = null">关闭</button></template>
    </BaseModal>

    <ToastMessage :message="toast"/>
  </div>
</template>

<style scoped>
.process-page{padding-bottom:28px}.back{border:0;background:transparent;color:#6f7f99;display:flex;align-items:center;gap:5px;font-size:11px;padding:0;margin-bottom:9px}
.candidate-head{padding:19px 21px;display:flex;align-items:center;justify-content:space-between;margin-bottom:15px}.candidate-head h1{font-size:22px;display:flex;gap:9px;align-items:center}.candidate-head p{font-size:10px;color:#7a8ba3;margin-top:7px}.head-actions{display:flex;gap:8px}
.stepper-card{padding:16px 18px;margin-bottom:15px}.stepper{display:flex;gap:10px;overflow-x:auto}.step{min-width:132px;flex:1;border:1px solid #e3eaf3;border-radius:10px;padding:9px 11px;display:flex;flex-direction:column;gap:4px}.step b{font-size:12px;color:#334155}.step small{font-size:10px;color:#8594a9}.step .dot{width:22px;height:22px;border-radius:50%;display:grid;place-items:center;background:#eef2f7;color:#8a9ab0}.step.ok{border-color:#bfe8d5;background:#f5fdf9}.step.ok .dot{background:#e4f8ef;color:#0b9c6c}.step.bad{border-color:#f5c9c9;background:#fff7f7}.step.bad .dot{background:#fdeaea;color:#d14343}.step.idle .dot{background:#eef2f7;color:#8a9ab0}
.process-grid{display:grid;grid-template-columns:minmax(620px,1.4fr) minmax(300px,.6fr);gap:15px}.list-card{padding:19px}.list-card header{display:flex;justify-content:space-between;align-items:flex-start}.list-card h2{font-size:18px}.list-card header p{font-size:9px;color:#95a3b6;margin-top:5px}
.item-list{margin-top:16px;display:flex;flex-direction:column;gap:10px}.item-card{display:flex;justify-content:space-between;align-items:center;gap:10px;border:1px solid #e3eaf3;border-radius:10px;padding:12px 14px;cursor:pointer;transition:.15s}.item-card:hover{border-color:#b8d2ff;background:#f8fbff}.item-card.bad{border-color:#f5c9c9;background:#fffafa}.item-card.ok{border-color:#cdebdc}.item-title{display:flex;align-items:center;gap:8px}.item-title h3{font-size:13px;color:#334155}.item-main>p{font-size:10px;color:#8594a9;margin-top:6px}.item-link{font-size:10px;color:#2563eb}
.tag{padding:1px 7px;border-radius:6px;background:#eef2f7;color:#6b7a90;font-size:9px}
.right-stack{display:flex;flex-direction:column;gap:15px}.overview-card,.offer-card{padding:17px}.overview-row{display:flex;justify-content:space-between;align-items:center;padding:9px 0;border-bottom:1px solid #eef2f7;font-size:11px;color:#7b8ba3}.overview-row b{color:#334155;font-size:12px}
.alert{margin-top:12px;border-radius:9px;padding:10px 11px;font-size:10px}.alert b{font-size:12px;display:block}.alert p{margin-top:4px;line-height:1.6}.alert.bad{background:#fff4f4;border:1px solid #f5c9c9;color:#b93838}.alert.warn{background:#fff7e8;border:1px solid #fde3b7;color:#a4690a}.alert.ok{background:#f2fbf7;border:1px solid #bfe8d5;color:#0b7a56}
.offer-hint{font-size:10px;color:#8594a9;line-height:1.6;margin:10px 0}.btn.block{width:100%;justify-content:center}
.state-card{padding:34px;text-align:center;color:#64748b;font-size:12px}.state-card.empty{display:flex;flex-direction:column;align-items:center;gap:8px}.state-card.empty b{font-size:14px;color:#334155}.state-card.empty p{font-size:10px;color:#8291a5}
.timeline-empty{display:flex;flex-direction:column;align-items:center;gap:6px;padding:36px 0;color:#8291a5;font-size:10px}.timeline-empty b{font-size:13px;color:#334155}
.detail-body{display:flex;flex-direction:column;gap:10px;max-height:52vh;overflow:auto}.detail-summary{display:flex;align-items:center;gap:10px;font-size:11px;color:#5f7089}.detail-note{font-size:10px;color:#7b8ba3;line-height:1.6}
.node-list{display:flex;flex-direction:column;gap:8px}.node-row{display:flex;gap:10px;border-bottom:1px solid #eef2f7;padding:8px 0}.node-round{flex:none;font-size:9px;color:#2563eb;background:#edf4ff;border-radius:6px;padding:3px 7px;height:fit-content}.node-row b{font-size:11px;color:#334155}.node-row small{display:block;font-size:9px;color:#95a3b6;margin-top:4px}.node-row p{font-size:9px;color:#7b8ba3;margin-top:4px;line-height:1.6}.detail-empty{font-size:10px;color:#9ba8b9}
</style>
