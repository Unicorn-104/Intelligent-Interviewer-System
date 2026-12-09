<template>
  <div class="onboarding-page">
    <section class="page-head">
      <h1>企业入驻流程</h1>
      <p>新建企业可提交资质申请入驻；已有企业可由成员搜索企业并选择角色申请加入。</p>
    </section>

    <section class="timeline">
      <div v-for="(step, i) in steps" :key="step.title" class="timeline-item">
        <div class="timeline-no">{{ i + 1 }}</div>
        <div class="timeline-body">
          <h2>{{ step.title }}</h2>
          <p>{{ step.desc }}</p>
        </div>
      </div>
    </section>

    <section class="two-col">
      <div class="panel">
        <h2>注册所需信息</h2>
        <p class="panel-sub">新建企业</p>
        <ul>
          <li>企业全称（与营业执照一致）</li>
          <li>营业执照图片（选填，JPG/PNG，5MB 以内，仅用于资质审核）</li>
          <li>统一社会信用代码（选填）</li>
          <li>所属行业、所在城市与企业规模</li>
          <li>联系人姓名与手机号、登录账号与密码</li>
        </ul>
        <p class="panel-sub">加入已有企业</p>
        <ul>
          <li>在注册页搜索并选择已入驻企业</li>
          <li>选择加入角色（HR、面试官或企业自定义角色）</li>
          <li>联系人姓名与手机号、登录账号与密码</li>
        </ul>
      </div>
      <div class="panel">
        <h2>审核说明</h2>
        <ul>
          <li>新建企业提交后企业与账号均为待审核状态，由平台核验资质</li>
          <li>加入已有企业的申请由该企业管理员或平台管理员审核</li>
          <li>审核通过后账号自动激活，按所选角色加入企业</li>
          <li>审核驳回时会给出原因，可修正后重新提交</li>
          <li>审核期间可先浏览平台能力与入驻说明</li>
        </ul>
      </div>
    </section>

    <section class="faq">
      <h2>常见问题</h2>
      <el-collapse v-model="activeFaq">
        <el-collapse-item title="注册后可以立即登录使用吗？" name="1">
          不可以。注册后企业与账号处于待审核状态，需平台审核通过后才能使用企业招聘中心的完整功能。
        </el-collapse-item>
        <el-collapse-item title="审核需要多久？" name="2">
          审核由平台管理员处理，具体时间以平台通知为准。审核状态可在登录后的入驻审核页查看。
        </el-collapse-item>
        <el-collapse-item title="企业已经入驻，成员如何加入？" name="3">
          在注册页选择「企业名称」，搜索并选中已入驻企业，选择要加入的角色后提交申请，由该企业管理员或平台管理员审核通过后即可加入。
        </el-collapse-item>
        <el-collapse-item title="企业名称重复怎么办？" name="4">
          同一企业名称只能注册一次。如果企业已入驻，请直接搜索企业名称申请加入，无需重复注册；无法确认归属时可联系平台管理员核实。
        </el-collapse-item>
        <el-collapse-item title="审核被驳回后如何处理？" name="5">
          登录后可在入驻审核页查看驳回原因，修正企业信息后重新提交或联系平台管理员处理。
        </el-collapse-item>
      </el-collapse>
    </section>

    <section class="bottom-cta">
      <div>
        <h2>开始提交企业入驻申请</h2>
        <p>新建企业填写资质信息，或搜索已入驻企业申请加入。</p>
      </div>
      <router-link class="btn primary" to="/enterprise/register">企业入驻注册</router-link>
    </section>
  </div>
</template>

<script setup>
import { ref } from 'vue'

const activeFaq = ref(['1'])

const steps = [
  {
    title: '提交入驻申请',
    desc: '新建企业填写企业名称、资质与联系人信息；已有企业可直接搜索企业并选择加入角色。'
  },
  {
    title: '资质或成员审核',
    desc: '新建企业由平台核验企业资质；加入已有企业的申请由该企业管理员或平台管理员审核。'
  },
  { title: '登录企业中心', desc: '使用注册账号登录，进入入驻审核页查看审核结果。' },
  { title: '配置并开始招聘', desc: '审核通过后配置部门、成员与招聘流程，发布岗位开始招聘。' }
]
</script>

<style lang="scss" scoped>
.onboarding-page {
  max-width: 980px;
  margin: 0 auto;
  padding: 44px 20px 60px;
}
.page-head {
  margin-bottom: 30px;
  h1 {
    margin: 0 0 12px;
    font-size: 30px;
  }
  p {
    margin: 0;
    color: #6b7688;
    font-size: 15px;
  }
}
.timeline {
  display: flex;
  flex-direction: column;
  gap: 14px;
  margin-bottom: 32px;
}
.timeline-item {
  display: grid;
  grid-template-columns: 44px 1fr;
  gap: 16px;
  background: #fff;
  border: 1px solid #e8ecf2;
  border-radius: 12px;
  padding: 20px 22px;
}
.timeline-no {
  width: 34px;
  height: 34px;
  border-radius: 50%;
  background: #2f6bff;
  color: #fff;
  font-weight: 600;
  display: flex;
  align-items: center;
  justify-content: center;
}
.timeline-body {
  h2 {
    margin: 0 0 6px;
    font-size: 17px;
  }
  p {
    margin: 0;
    color: #6b7688;
    font-size: 14px;
    line-height: 1.7;
  }
}
.two-col {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 16px;
}
.panel {
  background: #fff;
  border: 1px solid #e8ecf2;
  border-radius: 12px;
  padding: 22px;
  h2 {
    margin: 0 0 12px;
    font-size: 17px;
  }
  .panel-sub {
    margin: 12px 0 4px;
    color: #2f6bff;
    font-size: 13px;
    font-weight: 600;
  }
  ul {
    margin: 0;
    padding-left: 18px;
    color: #5a6577;
    font-size: 14px;
    line-height: 1.9;
  }
}
.faq {
  margin-top: 32px;
  background: #fff;
  border: 1px solid #e8ecf2;
  border-radius: 12px;
  padding: 8px 22px 16px;
  h2 {
    margin: 16px 0 8px;
    font-size: 17px;
  }
}
.bottom-cta {
  margin-top: 32px;
  background: #eef3ff;
  border-radius: 14px;
  padding: 30px 32px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 20px;
  h2 {
    margin: 0 0 8px;
    font-size: 20px;
  }
  p {
    margin: 0;
    color: #5a6577;
    font-size: 14px;
  }
}
.btn {
  padding: 11px 24px;
  border-radius: 8px;
  font-size: 14px;
  text-decoration: none;
  color: #2f6bff;
  border: 1px solid #c8d7ff;
  background: #fff;
  flex-shrink: 0;
  &.primary {
    background: #2f6bff;
    border-color: #2f6bff;
    color: #fff;
  }
}
@media (max-width: 760px) {
  .two-col {
    grid-template-columns: 1fr;
  }
  .bottom-cta {
    flex-direction: column;
    align-items: flex-start;
  }
}
</style>
