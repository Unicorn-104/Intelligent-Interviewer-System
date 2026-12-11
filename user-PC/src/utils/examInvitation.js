const TITLE = /^【笔试邀请(?:·([^】]*))?】/
const URL_MATCH = /https?:\/\/[^\s<>"'，。！？；：、（）【】《》]+|(?<![\w/:.?&=%-])\/(?:user\/)?(?:agent\/)?exam\/?\?[^\s<>"'，。！？；：、（）【】《》]+/gi
const EXAM_PATH = /^\/(?:user\/)?(?:agent\/)?exam\/?$/

/**
 * 解析企业 HR 发送的笔试邀请文本。
 * 只返回合法的 scheduleId，页面用本地 /exam 路由打开，不直接信任消息中的域名。
 */
export function parseExamInvitation(content) {
  if (typeof content !== 'string') return null
  const text = content.trim()
  const tag = TITLE.exec(text)
  if (!tag) return null
  for (const urlMatch of text.slice(tag[0].length).matchAll(URL_MATCH)) {
    let target
    try {
      const candidate = urlMatch[0].replace(/[)\].,!?;:]+$/, '')
      target = new URL(candidate, 'http://local')
    } catch { continue }
    if (!['http:', 'https:'].includes(target.protocol) || target.username || target.password || !EXAM_PATH.test(target.pathname)) continue
    const ids = target.searchParams.getAll('scheduleId')
    if (ids.length !== 1 || !/^\d+$/.test(ids[0])) continue
    const scheduleId = Number(ids[0])
    if (!Number.isSafeInteger(scheduleId) || scheduleId <= 0) continue
    const paperName = (tag[1] || '').trim() || '在线笔试'
    const detail = text.slice(tag[0].length, tag[0].length + urlMatch.index).trim()
      .replace(/[：:\s]*请点击链接进入[：:]?\s*$/, '')
      .replace(/[，,。；;\s：:]+$/, '').trim() || '请查看笔试安排并进入考试'
    return { scheduleId, paperName, detail }
  }
  return null
}
