import test from 'node:test'
import assert from 'node:assert/strict'
import {
  parseTime,
  addDateRange,
  selectDictLabel,
  selectDictLabels,
  sprintf,
  parseStrEmpty,
  mergeRecursive,
  handleTree,
  tansParams,
  getNormalPath,
  blobValidate
} from '../src/utils/ruoyi.js'
import { isPathMatch, isEmpty, isExternal, validEmail, isArray } from '../src/utils/validate.js'

test('parseTime 支持时间戳与字符串', () => {
  assert.equal(parseTime(1733011200), '2024-12-01 08:00:00')
  assert.equal(parseTime('2026-11-30 09:05:06', '{y}/{m}/{d}'), '2026/11/30')
  assert.equal(parseTime(''), null)
})

test('parseTime 支持中文星期占位符', () => {
  assert.equal(parseTime('2026-11-30 00:00:00', '{a}'), '一')
})

test('addDateRange 写入 beginTime/endTime 并保留原 params', () => {
  const params = { pageNum: 1, params: { keep: 'x' } }
  const result = addDateRange(params, ['2026-01-01', '2026-01-31'])
  assert.equal(result.params.beginTime, '2026-01-01')
  assert.equal(result.params.endTime, '2026-01-31')
  assert.equal(result.params.keep, 'x')
})

test('addDateRange 支持自定义前缀并可修复非对象 params', () => {
  const result = addDateRange({ params: 'bad' }, ['a', 'b'], 'CreateTime')
  assert.equal(result.params.beginCreateTime, 'a')
  assert.equal(result.params.endCreateTime, 'b')
})

test('selectDictLabel 命中返回值对应文案，未命中回显原值', () => {
  const dict = [
    { value: '0', label: '正常' },
    { value: '1', label: '停用' }
  ]
  assert.equal(selectDictLabel(dict, '1'), '停用')
  assert.equal(selectDictLabel(dict, '9'), '9')
  assert.equal(selectDictLabel(dict, undefined), '')
})

test('selectDictLabels 支持逗号串与数组，末尾不残留分隔符', () => {
  const dict = [
    { value: '0', label: '正常' },
    { value: '1', label: '停用' }
  ]
  assert.equal(selectDictLabels(dict, '0,1'), '正常,停用')
  assert.equal(selectDictLabels(dict, ['0']), '正常')
  assert.equal(selectDictLabels(dict, ''), '')
})

test('sprintf 按顺序替换 %s，缺参返回空串', () => {
  assert.equal(sprintf('%s 共 %s 条', '题库', 3), '题库 共 3 条')
  assert.equal(sprintf('%s %s', 'only'), '')
})

test('parseStrEmpty 把空值语义统一为空串', () => {
  assert.equal(parseStrEmpty(null), '')
  assert.equal(parseStrEmpty('undefined'), '')
  assert.equal(parseStrEmpty('正常'), '正常')
})

test('mergeRecursive 合并嵌套对象', () => {
  const source = { a: 1, nested: { x: 1 } }
  const result = mergeRecursive(source, { b: 2, nested: { y: 2 } })
  assert.deepEqual(result, { a: 1, b: 2, nested: { x: 1, y: 2 } })
})

test('handleTree 按 parentId 组装层级', () => {
  const data = [
    { id: 1, parentId: 0, name: '根' },
    { id: 2, parentId: 1, name: '子' }
  ]
  const tree = handleTree(data)
  assert.equal(tree.length, 1)
  assert.equal(tree[0].children[0].name, '子')
})

test('tansParams 过滤空值并展开对象参数', () => {
  const query = tansParams({ pageNum: 1, name: '', params: { beginTime: '2026-11-30' } })
  assert.match(query, /pageNum=1&/)
  assert.match(query, /params%5BbeginTime%5D=2026-11-30&/)
  assert.doesNotMatch(query, /name=/)
})

test('getNormalPath 合并重复斜杠并去掉结尾斜杠', () => {
  assert.equal(getNormalPath('/admin//index/'), '/admin/index')
  assert.equal(getNormalPath('/admin/index'), '/admin/index')
  assert.equal(getNormalPath(''), '')
})

test('blobValidate 识别 json 响应', () => {
  assert.equal(blobValidate({ type: 'application/json' }), false)
  assert.equal(blobValidate({ type: 'application/octet-stream' }), true)
})

test('isPathMatch 支持 * 与 ** 通配', () => {
  assert.equal(isPathMatch('/admin/*', '/admin/index'), true)
  assert.equal(isPathMatch('/admin/*', '/admin/a/b'), false)
  assert.equal(isPathMatch('/admin/**', '/admin/a/b'), true)
})

test('isEmpty 覆盖空字符串与 undefined 字符串', () => {
  assert.equal(isEmpty(''), true)
  assert.equal(isEmpty('undefined'), true)
  assert.equal(isEmpty('0'), false)
})

test('isExternal 只把外链协议判为外链', () => {
  assert.equal(isExternal('https://ruoyi.vip'), true)
  assert.equal(isExternal('/admin/index'), false)
})

test('validEmail 与 isArray 基础校验', () => {
  assert.equal(validEmail('qa@example.com'), true)
  assert.equal(validEmail('qa@example'), false)
  assert.equal(isArray([]), true)
  assert.equal(isArray({}), false)
})
