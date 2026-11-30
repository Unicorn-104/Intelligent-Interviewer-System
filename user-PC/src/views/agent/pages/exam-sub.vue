<template>
  <div class="candidate-page--exam-sub">
  <div class="sub">
    <header class="sub-head">
      <strong>笔试副机位</strong>
      <span v-if="info.candidateName">{{ info.candidateName }} · {{ info.paperName }}</span>
    </header>

    <!-- 副机位网络断开时持续提示，恢复后自动消失 -->
    <div v-if="state === 'live' && netAlert" class="sub-offline" role="alert">
      <b>网络连接已断开</b>
      <span>心跳上报连续失败，正在自动重试。请检查手机网络，恢复前主机位会提示副机位掉线。</span>
    </div>

    <main class="sub-body">
      <div v-if="state === 'confirm'" class="sub-card confirm">
        <h2>开启第二机位监考</h2>
        <p>请将手机固定在侧后方约 45°，拍摄桌面、电脑屏幕与考生全景；考试全程请保持本页面在前台，不要锁屏。</p>
        <p>点击下方按钮后将开启手机摄像头，浏览器会请求摄像头与麦克风权限，请选择「允许」。</p>
        <button type="button" class="primary" @click="join">开启第二机位</button>
      </div>
      <div v-else-if="state === 'connecting'" class="sub-card">正在开启摄像头，请在弹窗中选择「允许」...</div>
      <div v-else-if="state === 'error'" class="sub-card err">
        <h2>无法加入副机位</h2>
        <p>{{ error }}</p>
        <button type="button" @click="retry">重试</button>
      </div>
      <template v-else-if="state === 'live'">
        <div class="sub-video-wrap">
          <video ref="video" class="sub-video" autoplay muted playsinline></video>
        </div>
        <div class="sub-status"><i class="dot"></i>副机位已连接，请保持手机置于侧后方拍摄全景</div>
      </template>
    </main>

    <footer class="sub-foot">© 2026 企业级智能招聘面试官 Agent 系统</footer>
  </div>
  </div>
</template>

<script setup>
import { nextTick, onBeforeUnmount, onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import { Room, Track } from 'livekit-client'
import { resolveLivekitUrl } from '@/utils/livekitUrl'
import { subJoin, subLeave, subPing } from '@/api/agent/exam'

const route = useRoute()
const recordId = Number(route.query.recordId || 0)
const code = String(route.query.code || '')

const state = ref('confirm')
const error = ref('')
const info = ref({})
const video = ref(null)
const netAlert = ref(false)
let room = null
let pingTimer = null
let pingFails = 0

async function join() {
  if (state.value === 'connecting') return
  state.value = 'connecting'
  error.value = ''
  try {
    if (!recordId || !code) throw new Error('副机位链接不完整')
    if (!window.isSecureContext || !navigator.mediaDevices?.getUserMedia) {
      throw new Error('当前地址不是 HTTPS 安全环境，浏览器已禁用摄像头。请改用 https://' + location.host + ' 打开，并在证书提示中继续访问')
    }
    const res = await subJoin({ recordId, code })
    const d = res.data || {}
    info.value = d
    room = new Room()
    await room.connect(resolveLivekitUrl(d.url), d.token)
    await withTimeout(room.localParticipant.setCameraEnabled(true, {
      camera: { facingMode: { ideal: 'environment' } }
    }), 15000, '未获得摄像头画面：请在弹出的权限提示中点击「允许」；若没有弹出，请在浏览器地址栏的网站设置中手动允许摄像头，然后点「重试」')
    const track = room.localParticipant.getTrackPublication(Track.Source.Camera)?.track
    // 先切到 live 让 video 节点渲染出来，再挂载画面，否则画面框为空
    state.value = 'live'
    await nextTick()
    if (track && video.value) track.attach(video.value)
    pingTimer = setInterval(async () => {
      try {
        await subPing({ recordId, code })
        pingFails = 0
        netAlert.value = false
      } catch (e) {
        // 连续两次心跳失败判定网络断开，持续提示直到恢复
        pingFails++
        if (pingFails >= 2) netAlert.value = true
      }
    }, 15000)
  } catch (e) {
    state.value = 'error'
    error.value = e?.message || '加入失败，请检查网络与摄像头权限'
  }
}

function leave() {
  if (room) {
    try { room.localParticipant.setCameraEnabled(false) } catch (e) { /* ignore */ }
    try { room.disconnect() } catch (e) { /* ignore */ }
    room = null
  }
  if (pingTimer) clearInterval(pingTimer)
  pingTimer = null
  if (recordId && code) {
    // 页面关闭时尽力上报断开（keepalive 保证请求发出）
    fetch('/dev-api/candidate/exam/sub/leave', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ recordId, code }),
      keepalive: true
    }).catch(() => { /* ignore */ })
  }
}

function retry() { join() }

function withTimeout(promise, ms, message) {
  return Promise.race([
    promise,
    new Promise((_, reject) => setTimeout(() => reject(new Error(message)), ms))
  ])
}

const hideHandler = () => leave()
onMounted(() => {
  // 不再自动申请摄像头：须由用户点击「开启第二机位」触发，浏览器才会弹出权限确认
  if (!recordId || !code) {
    state.value = 'error'
    error.value = '副机位链接不完整，请重新扫描电脑上的二维码'
  }
  window.addEventListener('pagehide', hideHandler)
})
onBeforeUnmount(() => {
  window.removeEventListener('pagehide', hideHandler)
  if (state.value === 'live' && pingTimer) {
    subLeave({ recordId, code }).catch(() => { /* ignore */ })
  }
  leave()
})
</script>

<style scoped>
:where(.candidate-page--exam-sub){margin:0;background:#0F1722;font-family:"PingFang SC","Microsoft YaHei",system-ui,sans-serif}
.sub{min-height:100vh;display:flex;flex-direction:column;color:#E6EDF6}
.sub-head{padding:14px 16px;display:flex;flex-direction:column;gap:3px;border-bottom:1px solid #223047}
.sub-head strong{font-size:14px}
.sub-head span{color:#8FA1B8;font-size:11px}
.sub-offline{display:flex;flex-direction:column;gap:3px;padding:10px 16px;background:#3A1418;border-bottom:1px solid #7A2530;color:#FF8A92;font-size:12px;line-height:1.5}
.sub-offline b{color:#FF6B74;font-size:13px}
.sub-offline span{color:#D98C93}
.sub-body{flex:1;display:grid;place-items:center;padding:16px}
.sub-video-wrap{position:relative;width:min(92vw,520px);border-radius:14px;overflow:hidden}
.sub-video{display:block;width:100%;aspect-ratio:1/1;background:#000;object-fit:cover}
.sub-card{max-width:340px;padding:28px 22px;border:1px solid #223047;border-radius:14px;text-align:center;color:#8FA1B8;font-size:13px}
.sub-card button{height:38px;padding:0 24px;border:0;border-radius:8px;color:#fff;background:#2B7FFF;font-size:13px;font-weight:700;cursor:pointer}
.sub-card.confirm{color:#B9C7D9;text-align:left}
.sub-card.confirm h2{margin:0 0 10px;color:#E6EDF6;font-size:16px;text-align:center}
.sub-card.confirm p{margin:0 0 12px;line-height:1.65}
.sub-card.confirm button{display:block;width:100%;margin-top:6px}
.sub-card.err h2{margin:0 0 8px;color:#FF6B74;font-size:16px}
.sub-card.err p{margin:0 0 16px}
.sub-card.err button{height:34px;padding:0 20px;border:0;border-radius:8px;color:#fff;background:#2B7FFF;font-size:12px;font-weight:700;cursor:pointer}
.sub-status{display:flex;align-items:center;gap:8px;margin-top:14px;color:#3DD68C;font-size:12px}
.dot{width:8px;height:8px;border-radius:50%;background:#3DD68C;animation:candidate-page--exam-sub-blink 1.6s infinite}
@keyframes candidate-page--exam-sub-blink{0%,100%{opacity:1}50%{opacity:.3}}
.sub-foot{padding:12px;text-align:center;color:#4C5B70;font-size:10px}
</style>
