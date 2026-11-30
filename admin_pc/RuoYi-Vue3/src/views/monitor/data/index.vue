<template>
  <div class="app-container">
    <el-alert
      type="info"
      :closable="false"
      show-icon
      title="Druid 监控未开启"
      description="当前后端未启用 Druid stat-view-servlet，没有可嵌入的监控页。开启后可通过下方链接直接访问。"
    />
    <div class="doc-fallback">
      <p>如需在本页查看连接池与 SQL 监控，请在部署环境开启：</p>
      <pre>spring:
  datasource:
    druid:
      stat-view-servlet:
        enabled: true
        login-username: &lt;用户名&gt;
        login-password: &lt;密码&gt;
        allow: 127.0.0.1</pre>
      <p>并确保 Nginx 放行 <code>/druid/</code>，然后访问 <el-link type="primary" :href="url" target="_blank" rel="noopener">Druid 登录页</el-link>。</p>
    </div>
  </div>
</template>

<script setup name="MonitorData">
import { ref } from 'vue'

const base = import.meta.env.VITE_APP_BASE_API
const url = ref(base + '/druid/login.html')
</script>

<style scoped>
.doc-fallback {
  padding: 12px 4px;
  color: var(--el-text-color-regular);
  line-height: 1.9;
}
.doc-fallback pre {
  background: var(--el-fill-color-light);
  padding: 10px 12px;
  border-radius: 4px;
  font-size: 12px;
  overflow: auto;
}
</style>
