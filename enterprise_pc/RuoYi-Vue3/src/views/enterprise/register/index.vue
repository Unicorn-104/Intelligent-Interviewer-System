<template>
  <div class="register-page">
    <div class="register-wrap">
      <aside class="brand-panel">
        <p class="brand-eyebrow">企业招聘管理平台</p>
        <h2>让企业招聘<br />更智能、更高效</h2>
        <p class="brand-desc">
          从岗位发布、AI 简历筛选到面试安排、在线笔试与人才沉淀，一站式完成企业招聘全流程。
        </p>
        <ul class="brand-points">
          <li>岗位发布与招聘流程配置</li>
          <li>AI 简历筛选与候选人匹配</li>
          <li>面试、笔试与视频会议安排</li>
          <li>招聘漏斗与候选人数据分析</li>
        </ul>
        <p class="brand-foot">提交入驻申请后由平台审核，审核通过即可使用完整招聘功能。</p>
      </aside>
      <div class="register-card">
      <div class="card-head">
        <div class="head-text">
          <h1>企业入驻注册</h1>
          <p>提交后由平台审核，审核通过即可登录企业招聘中心。</p>
        </div>
        <router-link class="head-link" to="/enterprise/login">已有账号，去登录</router-link>
      </div>
      <el-steps :active="activeStep" align-center finish-status="success" class="wizard-steps">
        <el-step v-for="title in stepTitles" :key="title" :title="title" />
      </el-steps>
      <el-form ref="formRef" :model="form" :rules="rules" label-width="96px">
        <div v-show="currentStep === 'company'" class="step-panel">
          <el-form-item label="企业名称" prop="companyId">
            <el-select
              v-model="form.companyId"
              filterable
              remote
              :remote-method="searchCompanies"
              :loading="companyLoading"
              no-data-text="未找到企业，可选择「其他企业」手动填写"
              placeholder="输入关键字搜索已入驻企业"
              style="width: 100%"
              @change="onCompanyChange"
            >
              <el-option label="其他企业（手动填写）" value="other" />
              <el-option
                v-for="item in companyOptions"
                :key="item.companyId"
                :label="item.companyName"
                :value="item.companyId"
              />
            </el-select>
            <div v-if="isJoinExisting && selectedCompany" class="field-tip">
              已选择：{{ selectedCompany.companyName }}<template v-if="selectedCompanyHint">（{{ selectedCompanyHint }}）</template>
            </div>
            <div v-else class="field-tip">企业已入驻可直接搜索加入；未入驻请选择「其他企业」创建新企业。</div>
          </el-form-item>
        </div>

        <div v-show="currentStep === 'detail'" class="step-panel">
          <template v-if="isJoinExisting">
            <el-form-item label="加入角色" prop="roleId">
              <el-select v-model="form.roleId" placeholder="请选择加入角色" style="width: 100%">
                <el-option v-for="item in roleOptions" :key="item.roleId" :label="item.roleName" :value="item.roleId" />
              </el-select>
              <div class="field-tip">加入已有企业需经该企业管理员或平台管理员审核通过。</div>
            </el-form-item>
          </template>
          <template v-else>
            <el-form-item label="企业全称" prop="companyName">
              <el-input v-model="form.companyName" placeholder="请输入营业执照上的企业全称" />
              <div class="field-tip">请与营业执照上的企业全称完全一致，提交后不可随意修改。</div>
            </el-form-item>
            <el-form-item label="信用代码" prop="creditCode">
              <el-input v-model="form.creditCode" placeholder="统一社会信用代码（选填）" />
            </el-form-item>
            <el-form-item label="所属行业" prop="industry">
              <el-select v-model="form.industry" filterable clearable placeholder="请选择所属行业" style="width: 100%">
                <el-option v-for="item in industryOptions" :key="item" :label="item" :value="item" />
              </el-select>
            </el-form-item>
            <el-form-item label="所在城市" prop="city">
              <el-select
                v-model="form.city"
                filterable
                allow-create
                default-first-option
                clearable
                placeholder="请选择或输入城市"
                style="width: 100%"
              >
                <el-option v-for="item in cityOptions" :key="item" :label="item" :value="item" />
              </el-select>
            </el-form-item>
            <el-form-item label="企业规模" prop="companySize">
              <el-select v-model="form.companySize" filterable clearable placeholder="请选择企业规模" style="width: 100%">
                <el-option v-for="item in companySizeOptions" :key="item" :label="item" :value="item" />
              </el-select>
            </el-form-item>
            <el-form-item label="营业执照" prop="licenseUrl">
              <div class="license-box">
                <el-upload
                  class="license-upload"
                  :show-file-list="false"
                  :http-request="handleLicenseUpload"
                  :disabled="licenseUploading"
                  accept="image/jpeg,image/png,image/jpg"
                >
                  <img v-if="form.licenseUrl" :src="form.licenseUrl" class="license-preview" alt="营业执照" />
                  <div v-else class="license-empty">
                    <span>{{ licenseUploading ? '上传中…' : '点击上传营业执照' }}</span>
                  </div>
                </el-upload>
                <div class="field-tip">支持 JPG/PNG，5MB 以内；仅用于平台资质审核，不展示给求职者。</div>
              </div>
            </el-form-item>
          </template>
        </div>

        <div v-show="currentStep === 'contact'" class="step-panel">
          <el-form-item label="联系人" prop="contactName">
            <el-input v-model="form.contactName" placeholder="请输入联系人姓名" />
          </el-form-item>
          <el-form-item label="手机号" prop="phone">
            <el-input v-model="form.phone" placeholder="请输入联系人手机号" />
          </el-form-item>
          <el-form-item label="邮箱" prop="email">
            <el-input v-model="form.email" placeholder="选填" />
          </el-form-item>
        </div>

        <div v-show="currentStep === 'account'" class="step-panel">
          <el-form-item label="账号" prop="username">
            <el-input v-model="form.username" placeholder="2-20 个字符" />
          </el-form-item>
          <el-form-item label="密码" prop="password">
            <el-input v-model="form.password" type="password" show-password placeholder="5-20 个字符" />
          </el-form-item>
          <el-form-item label="确认密码" prop="confirmPassword">
            <el-input v-model="form.confirmPassword" type="password" show-password placeholder="再次输入密码" />
          </el-form-item>
          <el-form-item v-if="captchaEnabled" label="验证码" prop="code">
            <div class="captcha-row">
              <el-input v-model="form.code" placeholder="请输入验证码" @keyup.enter="handleNext" />
              <img :src="codeUrl" class="captcha-img" @click="getCode" />
            </div>
          </el-form-item>
          <el-form-item prop="agreed">
            <el-checkbox v-model="form.agreed">我已阅读并同意</el-checkbox>
            <el-link type="primary" :underline="false" @click="agreementVisible = true">《企业入驻协议》</el-link>
          </el-form-item>
        </div>
      </el-form>

      <div class="wizard-actions">
        <el-button v-if="activeStep > 0" @click="activeStep--">上一步</el-button>
        <el-button type="primary" :loading="loading" @click="handleNext">
          {{ isLastStep ? '提交入驻申请' : '下一步' }}
        </el-button>
      </div>
      <el-dialog v-model="agreementVisible" title="企业入驻协议" width="560px" append-to-body>
        <div class="agreement-text">
          <p>1. 入驻需提交真实、有效的企业名称、统一社会信用代码及营业执照等资质材料。</p>
          <p>2. 平台将在 1–3 个工作日内完成审核，审核期间请保持经办人手机号畅通。</p>
          <p>3. 同一企业请勿重复提交入驻申请；企业名称、执照信息不一致时，平台有权退回申请。</p>
          <p>4. 加入已有企业需经该企业管理员或平台管理员审核通过后生效。</p>
          <p>5. 审核通过后请妥善保管账号密码，不得转借他人使用；营业执照仅用于资质审核，不展示给求职者。</p>
        </div>
        <template #footer>
          <el-button type="primary" @click="agreementVisible = false">我知道了</el-button>
        </template>
      </el-dialog>
      <div class="card-foot">
        <router-link to="/enterprise/portal">先逛逛，浏览公开岗位</router-link>
      </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, getCurrentInstance, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessageBox } from 'element-plus'
import { getCodeImg } from '@/api/login'
import { registerEnterprise, listRegisterCompanies, listRegisterRoles, uploadEnterpriseLicense } from '@/api/portal'

const router = useRouter()
const { proxy } = getCurrentInstance()

const industryOptions = [
  '互联网/IT',
  '金融',
  '制造业',
  '教育',
  '医疗健康',
  '房地产/建筑',
  '消费/零售',
  '物流/交通',
  '能源/环保',
  '文化/传媒',
  '专业服务',
  '其他'
]
const companySizeOptions = ['1-49人', '50-99人', '100-499人', '500-999人', '1000-4999人', '5000人以上']
const cityOptions = [
  '北京', '上海', '广州', '深圳', '杭州', '南京', '苏州', '成都', '武汉', '西安',
  '重庆', '天津', '长沙', '郑州', '青岛', '厦门', '合肥', '宁波', '无锡', '佛山',
  '东莞', '济南', '福州', '大连', '沈阳', '昆明', '南昌', '贵阳', '石家庄', '哈尔滨',
  '长春', '太原', '南宁', '兰州', '乌鲁木齐', '呼和浩特', '海口', '银川', '西宁', '拉萨', '其他'
]

const form = reactive({
  companyId: '',
  roleId: '',
  companyName: '',
  creditCode: '',
  industry: '',
  city: '',
  companySize: '',
  licenseUrl: '',
  contactName: '',
  phone: '',
  email: '',
  username: '',
  password: '',
  confirmPassword: '',
  code: '',
  uuid: '',
  agreed: false
})

const isJoinExisting = computed(() => form.companyId !== 'other' && form.companyId !== '' && form.companyId != null)

const companyOptions = ref([])
const roleOptions = ref([])
const companyLoading = ref(false)
const selectedCompany = ref(null)
const licenseUploading = ref(false)
const agreementVisible = ref(false)
let searchTimer = null

const selectedCompanyHint = computed(() => {
  const company = selectedCompany.value
  if (!company) return ''
  return [company.city, company.industry].filter(Boolean).join(' · ')
})

function searchCompanies(query) {
  clearTimeout(searchTimer)
  searchTimer = setTimeout(() => {
    companyLoading.value = true
    listRegisterCompanies(query || '')
      .then(res => {
        companyOptions.value = res.data || []
      })
      .catch(() => {})
      .finally(() => {
        companyLoading.value = false
      })
  }, 300)
}

function onCompanyChange(value) {
  form.roleId = ''
  roleOptions.value = []
  selectedCompany.value = null
  if (value && value !== 'other') {
    selectedCompany.value = companyOptions.value.find(item => item.companyId === value) || null
    listRegisterRoles(value)
      .then(res => {
        roleOptions.value = res.data || []
      })
      .catch(() => {
        roleOptions.value = []
      })
  }
}

function handleLicenseUpload(option) {
  const file = option.file
  if (!['image/jpeg', 'image/png', 'image/jpg'].includes(file.type)) {
    proxy.$modal.msgError('仅支持 JPG/PNG 格式图片')
    return
  }
  if (file.size > 5 * 1024 * 1024) {
    proxy.$modal.msgError('图片大小不能超过 5MB')
    return
  }
  licenseUploading.value = true
  uploadEnterpriseLicense(file)
    .then(res => {
      form.licenseUrl = res.url || ''
      if (form.licenseUrl) proxy.$modal.msgSuccess('营业执照上传成功')
    })
    .catch(() => {})
    .finally(() => {
      licenseUploading.value = false
    })
}

const validateConfirm = (rule, value, callback) => {
  if (form.password !== value) {
    callback(new Error('两次输入的密码不一致'))
  } else {
    callback()
  }
}

const validateCompanyName = (rule, value, callback) => {
  if (isJoinExisting.value) {
    callback()
  } else if (!value || !value.trim()) {
    callback(new Error('请输入企业全称'))
  } else {
    callback()
  }
}

const validateRole = (rule, value, callback) => {
  if (isJoinExisting.value && !value) {
    callback(new Error('请选择加入角色'))
  } else {
    callback()
  }
}

const validateAgreed = (rule, value, callback) => {
  if (!value) {
    callback(new Error('请阅读并同意企业入驻协议'))
  } else {
    callback()
  }
}

const rules = {
  companyId: [{ required: true, message: '请选择企业', trigger: 'change' }],
  companyName: [{ validator: validateCompanyName, trigger: 'blur' }],
  roleId: [{ validator: validateRole, trigger: 'change' }],
  contactName: [{ required: true, message: '请输入联系人', trigger: 'blur' }],
  phone: [
    { required: true, message: '请输入手机号', trigger: 'blur' },
    { pattern: /^1[3-9]\d{9}$/, message: '请输入正确的手机号', trigger: 'blur' }
  ],
  username: [
    { required: true, message: '请输入账号', trigger: 'blur' },
    { min: 2, max: 20, message: '账号长度必须介于 2 和 20 之间', trigger: 'blur' }
  ],
  password: [
    { required: true, message: '请输入密码', trigger: 'blur' },
    { min: 5, max: 20, message: '密码长度必须介于 5 和 20 之间', trigger: 'blur' }
  ],
  confirmPassword: [
    { required: true, message: '请再次输入密码', trigger: 'blur' },
    { validator: validateConfirm, trigger: 'blur' }
  ],
  code: [{ required: true, message: '请输入验证码', trigger: 'change' }],
  agreed: [{ validator: validateAgreed, trigger: 'change' }]
}

const loading = ref(false)
const captchaEnabled = ref(true)
const codeUrl = ref('')

const activeStep = ref(0)
const stepKeys = ['company', 'detail', 'contact', 'account']
const currentStep = computed(() => stepKeys[activeStep.value])
const isLastStep = computed(() => activeStep.value === stepKeys.length - 1)
const stepTitles = computed(() =>
  isJoinExisting.value
    ? ['选择企业', '加入角色', '联系人', '登录并提交']
    : ['企业归属', '企业资料', '联系人', '登录并提交']
)
const stepFields = computed(() => [
  ['companyId'],
  isJoinExisting.value ? ['roleId'] : ['companyName', 'creditCode', 'industry', 'city', 'companySize', 'licenseUrl'],
  ['contactName', 'phone', 'email'],
  [...(captchaEnabled.value ? ['code'] : []), 'username', 'password', 'confirmPassword', 'agreed']
])

async function handleNext() {
  if (isLastStep.value) {
    handleSubmit()
    return
  }
  try {
    await proxy.$refs.formRef.validateField(stepFields.value[activeStep.value])
    activeStep.value++
  } catch (e) {
    // 校验未通过时停留在当前步骤
  }
}

function getCode() {
  getCodeImg().then(res => {
    captchaEnabled.value = res.captchaEnabled === undefined ? true : res.captchaEnabled
    if (captchaEnabled.value) {
      codeUrl.value = 'data:image/gif;base64,' + res.img
      form.uuid = res.uuid
    }
  })
}

function handleSubmit() {
  proxy.$refs.formRef.validate(valid => {
    if (!valid) return
    loading.value = true
    const payload = {
      contactName: form.contactName,
      phone: form.phone,
      email: form.email,
      username: form.username,
      password: form.password,
      code: form.code,
      uuid: form.uuid
    }
    if (isJoinExisting.value) {
      payload.companyId = form.companyId
      payload.roleId = form.roleId
    } else {
      payload.companyName = form.companyName
      payload.creditCode = form.creditCode
      payload.industry = form.industry
      payload.city = form.city
      payload.companySize = form.companySize
      payload.licenseUrl = form.licenseUrl
    }
    registerEnterprise(payload)
      .then(() => {
        const message = isJoinExisting.value
          ? '加入申请已提交，请等待企业管理员或平台管理员审核。审核通过后即可登录企业招聘中心。'
          : '企业入驻申请已提交，请等待平台审核。审核通过后即可使用账号登录。'
        ElMessageBox.alert(message, '提交成功', { type: 'success' })
          .then(() => router.push('/enterprise/login'))
          .catch(() => {})
      })
      .catch(() => {
        if (captchaEnabled.value) getCode()
      })
      .finally(() => {
        loading.value = false
      })
  })
}

getCode()
searchCompanies('')
</script>

<style lang="scss" scoped>
.register-page {
  min-height: 100vh;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 40px 24px;
  background:
    linear-gradient(110deg, rgba(238, 242, 249, 0.62) 0%, rgba(238, 242, 249, 0.3) 45%, rgba(226, 235, 248, 0.6) 100%),
    #eef2f9 url('@/assets/images/register-office.jpg') center / cover no-repeat;
}
.register-wrap {
  display: flex;
  align-items: stretch;
  gap: 36px;
  width: 1080px;
  max-width: 100%;
}
.brand-panel {
  position: relative;
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  padding: 40px 36px;
  border-radius: 14px;
  overflow: hidden;
  color: #fff;
  background: linear-gradient(150deg, #1b3ea8 0%, #2f6bff 58%, #5a8bff 100%);
  box-shadow: 0 18px 48px rgba(11, 39, 110, 0.18);
  &::before {
    content: '';
    position: absolute;
    top: -90px;
    right: -80px;
    width: 260px;
    height: 260px;
    border-radius: 50%;
    background: rgba(255, 255, 255, 0.12);
  }
  &::after {
    content: '';
    position: absolute;
    bottom: -110px;
    left: -70px;
    width: 240px;
    height: 240px;
    border-radius: 50%;
    background: rgba(120, 190, 255, 0.22);
  }
  .brand-eyebrow {
    position: relative;
    margin: 0 0 18px;
    font-size: 13px;
    letter-spacing: 2px;
    color: rgba(255, 255, 255, 0.78);
  }
  h2 {
    position: relative;
    margin: 0 0 16px;
    font-size: 28px;
    line-height: 1.42;
    font-weight: 600;
    color: #fff;
  }
  .brand-desc {
    position: relative;
    margin: 0 0 28px;
    font-size: 14px;
    line-height: 1.8;
    color: rgba(255, 255, 255, 0.82);
  }
  .brand-points {
    position: relative;
    margin: 0 0 auto;
    padding: 0;
    list-style: none;
    li {
      position: relative;
      padding-left: 20px;
      margin-bottom: 14px;
      font-size: 14px;
      color: rgba(255, 255, 255, 0.92);
      &::before {
        content: '';
        position: absolute;
        left: 0;
        top: 7px;
        width: 8px;
        height: 8px;
        border-radius: 50%;
        background: #8fd0ff;
        box-shadow: 0 0 0 4px rgba(143, 208, 255, 0.22);
      }
    }
  }
  .brand-foot {
    position: relative;
    margin: 24px 0 0;
    padding-top: 16px;
    border-top: 1px solid rgba(255, 255, 255, 0.18);
    font-size: 12px;
    color: rgba(255, 255, 255, 0.72);
  }
}
.register-card {
  position: relative;
  flex-shrink: 0;
  width: 560px;
  max-width: 100%;
  background: #fff;
  border-radius: 14px;
  padding: 32px 32px 24px;
  box-shadow: 0 18px 48px rgba(11, 39, 110, 0.1);
}
@media (max-width: 1023px) {
  .brand-panel {
    display: none;
  }
  .register-wrap {
    width: 560px;
  }
}
.card-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: 16px;
  h1 {
    margin: 0 0 8px;
    font-size: 22px;
    color: #1f2733;
  }
  p {
    margin: 0;
    color: #8a94a6;
    font-size: 13px;
  }
  .head-link {
    flex-shrink: 0;
    margin-top: 4px;
    color: #2f6bff;
    font-size: 13px;
    text-decoration: none;
  }
}
.wizard-steps {
  margin: 4px 0 24px;
}
.step-panel {
  min-height: 260px;
}
.wizard-actions {
  display: flex;
  justify-content: flex-end;
  gap: 12px;
  margin-top: 4px;
  .el-button {
    min-width: 110px;
  }
}
.captcha-row {
  display: flex;
  gap: 12px;
  width: 100%;
}
.captcha-img {
  height: 32px;
  cursor: pointer;
  border-radius: 4px;
}
.field-tip {
  width: 100%;
  margin-top: 4px;
  color: #8a94a6;
  font-size: 12px;
  line-height: 18px;
}
.license-box {
  width: 100%;
}
.license-upload {
  :deep(.el-upload) {
    width: 140px;
    height: 88px;
    border: 1px dashed #c8d3e6;
    border-radius: 6px;
    overflow: hidden;
    background: #f7f9fc;
    cursor: pointer;
  }
}
.license-empty {
  width: 100%;
  height: 100%;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 0 10px;
  color: #8a94a6;
  font-size: 12px;
  text-align: center;
}
.license-preview {
  width: 100%;
  height: 100%;
  object-fit: cover;
}
.agreement-text {
  color: #4a5568;
  font-size: 13px;
  line-height: 22px;
  p {
    margin: 0 0 8px;
  }
}
.card-foot {
  margin-top: 18px;
  padding-top: 16px;
  border-top: 1px solid #eef1f6;
  text-align: center;
  font-size: 13px;
  color: #8a94a6;
  a {
    color: #6b7688;
    text-decoration: none;
    transition: color 0.2s;
    &:hover {
      color: #2f6bff;
    }
  }
}
</style>
