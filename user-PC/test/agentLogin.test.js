import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import { reactive, ref } from 'vue'
import { candidateAuthError } from '../src/utils/agentLogin.js'

test('登录连接超时、断网与网关异常显示中文，不误报为账号权限或密码错误', () => {
  for (const error of [new Error('timeout of 10000ms exceeded'), { code: 'ECONNABORTED' }, { code: 'ETIMEDOUT' }]) {
    assert.match(candidateAuthError(error), /请求超时/)
    assert.doesNotMatch(candidateAuthError(error), /无权限|密码错误/)
  }
  assert.match(candidateAuthError({ code: 'ERR_NETWORK' }), /无法连接登录服务/)
  for (const status of [502, 503, 504]) assert.match(candidateAuthError({ response: { status } }), /暂不可用/)
  assert.equal(candidateAuthError(new Error('账号或密码错误')), '账号或密码错误')
  assert.equal(candidateAuthError(new Error('账号已停用')), '账号已停用')
  assert.equal(candidateAuthError(null, '验证码发送失败'), '验证码发送失败')
})

function loginPage(overrides = {}) {
  const source = fs.readFileSync(new URL('../src/views/agent/pages/login.vue', import.meta.url), 'utf8')
    .match(/<script setup>([\s\S]*?)<\/script>/)[1].replace(/^import .*$/gm, '')
  const dependencies = {
    reactive, ref, candidateAuthError,
    useRoute: () => ({ query: { mode: 'account' } }),
    useRouter: () => ({ push: async () => {} }),
    useUserStore: () => ({ login: async () => {}, $reset() {} }),
    onMounted() {}, onBeforeUnmount() {},
    clearCandidateSession() {}, resetCandidateSecurityNotice() {}, removeToken() {},
    isValidAccountOrPhone: () => true,
    isValidPhoneNumber: () => true,
    isValidSmsCode: () => true,
    getCodeImg: async () => ({ captchaEnabled: true, img: 'test-image', uuid: 'test-uuid' }),
    candidateRedirect: () => '/index',
    ...overrides
  }
  return new Function(...Object.keys(dependencies), `${source}\nreturn { handleSubmit, switchMode, refreshCaptcha, form, loading, error, captchaImage, captchaStatus, captchaEnabled, captchaError }`)(...Object.values(dependencies))
}

test('登录和登录后身份读取使用独立的有限超时，保留鉴权参数且不延长所有接口', () => {
  const source = fs.readFileSync(new URL('../src/api/login.js', import.meta.url), 'utf8')
    .replace(/^import .*$/gm, '').replace(/^export /gm, '')
  const api = new Function('request', `${source}\nreturn { login, loginByAccountPassword, loginBySms, getInfo, logout }`)(config => config)
  const requests = [api.login('test-account', 'test-password', 'code', 'uuid'), api.loginByAccountPassword('test-account', 'test-password', 'code', 'uuid'), api.loginBySms('13800000000', '123456', 'code', 'uuid')]
  for (const config of requests) {
    assert.equal(config.method, 'post')
    assert.equal(config.timeout, 30000)
    assert.equal(config.headers.isToken, false)
    assert.equal(config.headers.repeatSubmit, false)
    assert.equal(config.data.code, 'code')
    assert.equal(config.data.uuid, 'uuid')
  }
  assert.equal(requests[0].url, '/login')
  assert.equal(requests[1].url, '/candidate/auth/login')
  assert.equal(requests[2].url, '/candidate/auth/login')
  assert.equal(requests[1].data.loginType, 'account_password')
  assert.equal(requests[2].data.loginType, 'sms')
  assert.equal(api.getInfo().timeout, 30000)
  assert.equal(api.getInfo().silentAuth, false)
  assert.equal(api.getInfo({ silentAuth: true }).silentAuth, true)
  assert.equal(api.getInfo().headers?.isToken, undefined)
  assert.equal(api.logout().timeout, undefined)
})

test('请求超时保留输入并解除按钮忙碌状态，等待期间重复点击只发一次登录请求', async () => {
  let rejectLogin
  let calls = 0
  const page = loginPage({ useUserStore: () => ({ $reset() {}, login: () => { calls++; return new Promise((resolve, reject) => { rejectLogin = reject }) } }) })
  page.form.account = 'isolated-account'
  page.form.password = 'test-only-password'
  page.form.agree = true
  await page.refreshCaptcha()
  page.form.code = '1234'
  const first = page.handleSubmit()
  assert.equal(page.loading.value, true)
  await page.handleSubmit()
  assert.equal(calls, 1)
  rejectLogin(new Error('timeout of 10000ms exceeded'))
  await first
  assert.equal(page.loading.value, false)
  assert.match(page.error.value, /请求超时/)
  assert.equal(page.form.account, 'isolated-account')
  assert.equal(page.form.password, 'test-only-password')
  assert.equal(page.form.code, '')
})

test('两种登录均拦截缺失图形验证码，提交时传递当前图形码和挑战标识', async () => {
  for (const mode of ['account', 'sms']) {
    const requests = []
    const page = loginPage({
      useRoute: () => ({ query: { mode } }),
      useUserStore: () => ({ $reset() {}, login: async form => { requests.push({ ...form }) } })
    })
    Object.assign(page.form, { account: 'candidate', phone: '13800000000', smsCode: '123456', password: 'test-password', agree: true })
    await page.handleSubmit()
    assert.equal(requests.length, 0)
    await page.refreshCaptcha()
    await page.handleSubmit()
    assert.equal(requests.length, 0)
    assert.match(page.error.value, /请输入图形验证码/)
    page.form.code = '7'
    await page.handleSubmit()
    assert.equal(requests.length, 1)
    assert.equal(requests[0].code, '7')
    assert.equal(requests[0].uuid, 'test-uuid')
    assert.equal(requests[0].loginType, mode === 'account' ? 'account_password' : 'sms')
  }
})

test('验证码请求乱序时旧图不覆盖新图，刷新立刻清空旧答案', async () => {
  const pending = []
  const page = loginPage({ getCodeImg: () => new Promise(resolve => pending.push(resolve)) })
  page.form.code = 'old-answer'
  page.form.uuid = 'old-uuid'
  const oldRequest = page.refreshCaptcha()
  assert.equal(page.form.code, '')
  assert.equal(page.form.uuid, '')
  const newRequest = page.refreshCaptcha()
  pending[1]({ img: 'new-image', uuid: 'new-uuid' })
  await newRequest
  pending[0]({ img: 'old-image', uuid: 'old-uuid' })
  await oldRequest
  assert.equal(page.form.uuid, 'new-uuid')
  assert.equal(page.captchaImage.value, 'data:image/jpeg;base64,new-image')
})

test('验证码加载失败阻止提交并可重试，后端关闭开关时不强制输入', async () => {
  let response = Promise.reject(new Error('图形验证码加载失败'))
  let requests = 0
  const page = loginPage({ getCodeImg: () => response, useUserStore: () => ({ $reset() {}, login: async () => { requests++ } }) })
  Object.assign(page.form, { account: 'candidate', password: 'test-password', agree: true })
  await page.refreshCaptcha()
  assert.equal(page.captchaStatus.value, 'error')
  assert.match(page.captchaError.value, /加载失败/)
  await page.handleSubmit()
  assert.equal(requests, 0)
  response = Promise.resolve({ captchaEnabled: false })
  await page.refreshCaptcha()
  assert.equal(page.captchaEnabled.value, false)
  await page.handleSubmit()
  assert.equal(requests, 1)
})

test('验证码错误后保留账号密码，清空并重新加载下一张验证码', async () => {
  let imageNumber = 0
  const page = loginPage({
    getCodeImg: async () => ({ img: `image-${++imageNumber}`, uuid: `uuid-${imageNumber}` }),
    useUserStore: () => ({ $reset() {}, login: async () => { throw new Error('验证码错误') } })
  })
  Object.assign(page.form, { account: 'candidate', password: 'test-password', agree: true })
  await page.refreshCaptcha()
  page.form.code = 'wrong'
  await page.handleSubmit()
  assert.equal(page.error.value, '验证码错误')
  assert.equal(page.form.account, 'candidate')
  assert.equal(page.form.password, 'test-password')
  assert.equal(page.form.code, '')
  assert.equal(page.form.uuid, 'uuid-2')
  assert.equal(page.loading.value, false)
})

test('离开登录页后未完成的验证码响应不能回填', async () => {
  let unmount
  let resolveImage
  const page = loginPage({ onBeforeUnmount: callback => { unmount = callback }, getCodeImg: () => new Promise(resolve => { resolveImage = resolve }) })
  const request = page.refreshCaptcha()
  unmount()
  resolveImage({ img: 'late', uuid: 'late' })
  await request
  assert.equal(page.form.uuid, '')
  assert.equal(page.captchaImage.value, '')
})
