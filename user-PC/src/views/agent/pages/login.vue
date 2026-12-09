<template>
  <div class="candidate-page--login">
  <header class="topbar">
    <div class="topbar-inner">
      <a class="brand" :href="appHref('/index')"><span class="mark">智</span>智聘 AI</a>
      <span class="hint">求职者端安全登录</span>
    </div>
  </header>

  <main class="page">
    <section class="login-card">
      <h1>登录求职者工作台</h1>
      <p class="sub">选择登录方式，继续管理你的求职进度</p>

      <div class="mode-tabs" role="tablist" aria-label="登录方式">
        <button class="mode-tab" :class="{ active: mode === 'sms' }" type="button" role="tab" :aria-selected="mode === 'sms'" @click="switchMode('sms')">短信验证码登录</button>
        <button class="mode-tab" :class="{ active: mode === 'account' }" type="button" role="tab" :aria-selected="mode === 'account'" @click="switchMode('account')">账号密码登录</button>
      </div>

      <form novalidate @submit.prevent="handleSubmit">
        <div v-if="mode === 'sms'" class="field">
          <label for="phone">手机号</label>
          <input id="phone" v-model.trim="form.phone" autocomplete="tel" maxlength="11" placeholder="请输入手机号" inputmode="numeric">
        </div>

        <div v-else class="field">
          <label for="account">手机号/账号</label>
          <input id="account" v-model.trim="form.account" autocomplete="username" maxlength="20" placeholder="请输入手机号或账号">
        </div>

        <div v-if="mode === 'sms'" class="field">
          <label for="smsCode">短信验证码</label>
          <div class="code-row">
            <input id="smsCode" v-model.trim="form.smsCode" autocomplete="one-time-code" maxlength="6" placeholder="请输入短信验证码" inputmode="numeric">
            <button class="code-button" type="button" :disabled="cooldown > 0 || sendingCode" @click="handleSendCode">{{ cooldown > 0 ? `${cooldown}s 后重试` : sendingCode ? '发送中...' : '获取验证码' }}</button>
          </div>
          <p v-if="devCode" class="dev-hint">本地开发验证码：{{ devCode }}</p>
        </div>

        <div v-else class="field">
          <label for="accountPassword">密码</label>
          <input id="accountPassword" v-model="form.password" autocomplete="current-password" maxlength="20" placeholder="请输入密码" type="password">
        </div>

        <div v-if="captchaEnabled" class="field">
          <label for="imageCode">图形验证码</label>
          <div class="captcha-row">
            <input id="imageCode" v-model.trim="form.code" autocomplete="off" maxlength="12" placeholder="请输入图中结果" :disabled="loading || captchaStatus !== 'ready'">
            <button class="captcha-image" type="button" :disabled="loading || captchaStatus === 'loading'" aria-label="刷新图形验证码" title="看不清？点击换一张" @click="refreshCaptcha">
              <img v-if="captchaImage" :src="captchaImage" alt="图形验证码，点击换一张" width="120" height="44">
              <span v-else>{{ captchaStatus === 'loading' ? '加载中…' : '点击重试' }}</span>
            </button>
          </div>
          <p v-if="captchaError" class="error" role="alert">{{ captchaError }}</p>
          <p v-else class="captcha-hint">输入图中的字符或算式结果，看不清可点击图片更换</p>
        </div>

        <p v-if="error" class="error" role="alert">{{ error }}</p>

        <label class="agree">
          <input v-model="form.agree" type="checkbox">
          <span>我已阅读并同意《隐私政策》和《用户协议》</span>
        </label>

        <button class="primary" :disabled="loading || captchaStatus !== 'ready'" type="submit">{{ loading ? '登录中...' : '登录' }}</button>
      </form>

      <div class="footer-link">还没有账号？ <a :href="appHref(`/register?redirect=${encodeURIComponent(candidateRedirect(route.query.redirect))}`)">立即注册</a> · <a :href="appHref('/index')">先逛逛</a></div>
    </section>
  </main>
  </div>
</template>

<script setup>
import { appHref, candidateRedirect } from '@/utils/agentNavigation'
import { onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { isValidAccountOrPhone, isValidPhoneNumber, isValidSmsCode } from '@/utils/agentValidation'
import { getCodeImg, sendSmsCode } from '@/api/login'
import useUserStore from '@/store/modules/user'
import { clearCandidateSession, resetCandidateSecurityNotice } from '@/utils/agentSession'
import { removeToken } from '@/utils/auth'
import { candidateAuthError } from '@/utils/agentLogin'

const route = useRoute()
const router = useRouter()
const userStore = useUserStore()

const mode = ref(route.query.mode === 'account' ? 'account' : 'sms')
const form = reactive({ account: '', phone: '', password: '', smsCode: '', code: '', uuid: '', agree: false, loginType: mode.value === 'account' ? 'account_password' : 'sms' })
const error = ref('')
const loading = ref(false)
const sendingCode = ref(false)
const cooldown = ref(0)
const devCode = ref('')
const captchaEnabled = ref(true)
const captchaImage = ref('')
const captchaStatus = ref('loading')
const captchaError = ref('')
let captchaRequest = 0
let disposed = false
let cooldownTimer

async function refreshCaptcha() {
  const request = ++captchaRequest
  form.code = ''
  form.uuid = ''
  captchaImage.value = ''
  captchaError.value = ''
  captchaStatus.value = 'loading'
  try {
    const result = await getCodeImg()
    if (disposed || request !== captchaRequest) return
    if (result.captchaEnabled !== false && (!result.img || !result.uuid)) {
      throw new Error('图形验证码加载失败，请点击重试')
    }
    captchaEnabled.value = result.captchaEnabled !== false
    if (captchaEnabled.value) {
      form.uuid = result.uuid
      captchaImage.value = `data:image/jpeg;base64,${result.img}`
    }
    captchaStatus.value = 'ready'
  } catch (requestError) {
    if (disposed || request !== captchaRequest) return
    captchaEnabled.value = true
    captchaStatus.value = 'error'
    captchaError.value = candidateAuthError(requestError, '图形验证码加载失败，请点击重试')
  }
}

function switchMode(nextMode) {
  if (loading.value || nextMode === mode.value) return
  mode.value = nextMode
  form.loginType = nextMode === 'sms' ? 'sms' : 'account_password'
  form.password = ''
  form.smsCode = ''
  devCode.value = ''
  error.value = ''
  refreshCaptcha()
}

async function handleSendCode() {
  if (sendingCode.value || cooldown.value > 0) return
  error.value = ''
  if (!isValidPhoneNumber(form.phone)) {
    error.value = '请输入正确的手机号'
    return
  }

  sendingCode.value = true
  try {
    const res = await sendSmsCode(form.phone, 'login')
    devCode.value = res.devCode || ''
    if (res.devCode) form.smsCode = res.devCode
    cooldown.value = 60
    cooldownTimer = window.setInterval(() => {
      cooldown.value -= 1
      if (cooldown.value <= 0) {
        window.clearInterval(cooldownTimer)
        cooldownTimer = undefined
      }
    }, 1000)
  } catch (requestError) {
    error.value = candidateAuthError(requestError, '验证码发送失败，请稍后重试')
  } finally {
    sendingCode.value = false
  }
}

function validate() {
  if (mode.value === 'account' && !isValidAccountOrPhone(form.account)) return '请输入正确的手机号或账号'
  if (mode.value === 'sms' && !isValidPhoneNumber(form.phone)) return '请输入正确的手机号'
  if (mode.value === 'sms' && !isValidSmsCode(form.smsCode)) return '请输入 6 位短信验证码'
  if (mode.value === 'account' && (!form.password || form.password.length < 5 || form.password.length > 20)) return '请输入 5 到 20 个字符的密码'
  if (captchaStatus.value !== 'ready') return '请先加载图形验证码'
  if (captchaEnabled.value && !form.code) return '请输入图形验证码'
  if (!form.agree) return '请先阅读并同意隐私政策和用户协议'
  return ''
}

async function handleSubmit() {
  if (loading.value) return
  error.value = validate()
  if (error.value) return

  loading.value = true
  resetCandidateLoginState()
  try {
    await userStore.login(form)
    await router.push(candidateRedirect(route.query.redirect))
  } catch (requestError) {
    error.value = candidateAuthError(requestError, '登录失败，请检查登录凭证')
    if (captchaEnabled.value) await refreshCaptcha()
  } finally {
    loading.value = false
  }
}

function resetCandidateLoginState() {
  clearCandidateSession()
  resetCandidateSecurityNotice()
  removeToken()
  userStore.$reset()
}

onMounted(() => {
  resetCandidateLoginState()
  refreshCaptcha()
})

onBeforeUnmount(() => {
  disposed = true
  captchaRequest += 1
  if (cooldownTimer) window.clearInterval(cooldownTimer)
})
</script>

<style>
:where(.candidate-page--login) .captcha-row{display:grid;grid-template-columns:minmax(0,1fr) 120px;gap:10px;align-items:center}
:where(.candidate-page--login) .captcha-row input{min-width:0}
:where(.candidate-page--login) .captcha-image{display:flex;align-items:center;justify-content:center;width:120px;height:44px;padding:0;overflow:hidden;border:1px solid #D8E1ED;border-radius:8px;background:#F7FAFF;color:#536981;cursor:pointer}
:where(.candidate-page--login) .captcha-image img{display:block;width:100%;height:100%;object-fit:contain}
:where(.candidate-page--login) .captcha-image:disabled{cursor:wait}
:where(.candidate-page--login) .captcha-image:focus-visible{outline:2px solid #2B7FFF;outline-offset:2px}
:where(.candidate-page--login) .captcha-hint{margin:6px 0 0;color:var(--muted);font-size:12px}
:where(.candidate-page--login){--p:#1A3C6E;--b:#2B7FFF;--bg:#F5F7FA;--card:#fff;--text:#172B4D;--muted:#6B7A90;--line:#E6EBF2;--soft:#EAF2FF;--shadow:0 12px 35px rgba(26,60,110,.1)}:where(.candidate-page--login) *{box-sizing:border-box}:where(.candidate-page--login){margin:0;background:var(--bg);color:var(--text);font:14px/1.6 "PingFang SC","Microsoft YaHei",system-ui,sans-serif}:where(.candidate-page--login) .topbar{height:72px;background:#fff;border-bottom:1px solid var(--line);display:flex;align-items:center}:where(.candidate-page--login) .topbar-inner{width:min(1240px,calc(100% - 48px));margin:auto;display:flex;align-items:center}:where(.candidate-page--login) .brand{display:flex;align-items:center;gap:10px;color:var(--p);text-decoration:none;font-weight:800;font-size:18px}:where(.candidate-page--login) .mark{width:34px;height:34px;border-radius:9px;display:grid;place-items:center;color:#fff;background:linear-gradient(145deg,#2B7FFF,#1A3C6E)}:where(.candidate-page--login) .hint{margin-left:auto;color:var(--muted);font-size:12px}:where(.candidate-page--login) .page{min-height:calc(100vh - 72px);display:grid;place-items:center;padding:36px 20px}:where(.candidate-page--login) .login-card{width:min(450px,100%);padding:34px 36px;border:1px solid var(--line);border-radius:14px;background:var(--card);box-shadow:var(--shadow)}:where(.candidate-page--login) h1{margin:0;color:var(--p);font-size:24px}:where(.candidate-page--login) .sub{margin:6px 0 22px;color:var(--muted);font-size:13px}:where(.candidate-page--login) .mode-tabs{display:grid;grid-template-columns:repeat(2,1fr);gap:4px;padding:4px;border-radius:8px;background:#F1F5FA}:where(.candidate-page--login) .mode-tab{height:36px;border:0;border-radius:6px;color:var(--muted);background:transparent;cursor:pointer;font-size:12px}:where(.candidate-page--login) .mode-tab.active{color:var(--p);background:#fff;box-shadow:0 2px 7px rgba(26,60,110,.1);font-weight:700}:where(.candidate-page--login) .field{margin-top:16px}:where(.candidate-page--login) .field label{display:block;margin-bottom:7px;font-weight:700;color:var(--p)}:where(.candidate-page--login) input{width:100%;height:44px;padding:0 13px;border:1px solid #D8E1ED;border-radius:8px;outline:none;background:#fff;color:var(--text)}:where(.candidate-page--login) input:focus{border-color:var(--b);box-shadow:0 0 0 3px rgba(43,127,255,.12)}:where(.candidate-page--login) .code-row{display:grid;grid-template-columns:1fr 122px;gap:10px}:where(.candidate-page--login) .code-button{height:44px;border:1px solid #BDD3F3;border-radius:8px;color:var(--b);background:#F7FAFF;cursor:pointer;font-size:12px}:where(.candidate-page--login) .code-button:hover:not(:disabled){background:var(--soft)}:where(.candidate-page--login) .code-button:disabled{color:#9AA8BA;cursor:not-allowed}:where(.candidate-page--login) .dev-hint{margin:6px 0 0;color:#4E8A68;font-size:12px}:where(.candidate-page--login) .agree{display:flex;gap:8px;align-items:flex-start;margin-top:16px;color:var(--muted);font-size:12px}:where(.candidate-page--login) .agree input{width:16px;height:16px;margin-top:3px}:where(.candidate-page--login) .error{min-height:20px;margin:9px 0 0;color:#C34B55;font-size:12px}:where(.candidate-page--login) .primary{width:100%;height:44px;margin-top:24px;border:0;border-radius:8px;color:#fff;background:var(--b);font-weight:800;cursor:pointer}:where(.candidate-page--login) .primary:hover{background:#1C66D6}:where(.candidate-page--login) .primary:disabled{background:#9BBBEA;cursor:not-allowed}:where(.candidate-page--login) .footer-link{margin-top:18px;color:var(--muted);text-align:center;font-size:12px}:where(.candidate-page--login) .footer-link a{color:var(--b);font-weight:700;text-decoration:none}:where(.candidate-page--login) .footer-link a:hover{text-decoration:underline}@media(max-width:520px){:where(.candidate-page--login) .topbar-inner{width:calc(100% - 28px)}:where(.candidate-page--login) .login-card{padding:28px 22px}:where(.candidate-page--login) .code-row{grid-template-columns:1fr 112px}:where(.candidate-page--login) .mode-tab{font-size:11px}}
</style>
