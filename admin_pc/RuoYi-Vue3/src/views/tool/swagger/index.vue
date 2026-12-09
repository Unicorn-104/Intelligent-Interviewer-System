<template>
  <div class="app-container">
    <div class="doc-bar">
      <span>接口文档由后端 springdoc 提供，下方加载的是 <code>/swagger-ui/index.html</code></span>
      <el-link type="primary" :href="url" target="_blank" rel="noopener">在新窗口打开</el-link>
    </div>
    <i-frame v-model:src="url"></i-frame>
  </div>
</template>

<script setup name="ToolSwagger">
import iFrame from '@/components/iFrame'
import { ref } from 'vue'

const base = import.meta.env.VITE_APP_BASE_API
const url = ref(base + '/swagger-ui/index.html')
</script>

<style scoped>
.doc-bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0 4px 10px;
  font-size: 13px;
  color: var(--el-text-color-secondary);
}
</style>
