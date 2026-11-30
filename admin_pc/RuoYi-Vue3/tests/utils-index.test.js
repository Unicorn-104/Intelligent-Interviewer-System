import test from 'node:test'
import assert from 'node:assert/strict'
import {
  formatDate,
  byteLength,
  cleanArray,
  param,
  param2Obj,
  objectMerge,
  deepClone,
  uniqueArr,
  makeMap,
  titleCase,
  camelCase,
  isNumberStr,
  getQueryObject
} from '../src/utils/index.js'

test('formatDate 对空值返回空串，对日期返回 yyyy-MM-dd HH:mm:ss', () => {
  assert.equal(formatDate(''), '')
  assert.equal(formatDate(null), '')
  assert.equal(formatDate(new Date(2026, 10, 30)), '2026-11-30 00:00:00')
})

test('byteLength 按 UTF-8 计算中文占 3 字节', () => {
  assert.equal(byteLength('abc'), 3)
  assert.equal(byteLength('中文'), 6)
})

test('cleanArray 过滤 falsy 值', () => {
  assert.deepEqual(cleanArray([0, 1, '', null, 'a', undefined]), [1, 'a'])
})

test('param 拼接查询串并编码', () => {
  assert.equal(param({ a: 1, b: '中' }), 'a=1&b=%E4%B8%AD')
  assert.equal(param({ a: undefined }), '')
  assert.equal(param(null), '')
})

test('param2Obj 解析查询串并解码', () => {
  assert.deepEqual(param2Obj('http://x/?a=1&b=%E4%B8%AD'), { a: '1', b: '中' })
  assert.deepEqual(param2Obj('http://x/'), {})
})

test('objectMerge 深合并且数组直接拷贝', () => {
  const merged = objectMerge({ a: 1, nested: { x: 1 } }, { nested: { y: 2 } })
  assert.deepEqual(merged, { a: 1, nested: { x: 1, y: 2 } })
  const source = [1, 2]
  const copy = objectMerge({}, source)
  assert.deepEqual(copy, [1, 2])
  assert.notEqual(copy, source)
})

test('deepClone 克隆嵌套结构且互不影响', () => {
  const origin = { a: 1, list: [{ b: 2 }] }
  const cloned = deepClone(origin)
  cloned.list[0].b = 99
  assert.equal(origin.list[0].b, 2)
})

test('uniqueArr 去重并保持顺序', () => {
  assert.deepEqual(uniqueArr([2, 1, 2, 3, 1]), [2, 1, 3])
})

test('makeMap 返回成员判断函数，支持忽略大小写', () => {
  assert.equal(!!makeMap('a,b')('a'), true)
  assert.equal(!!makeMap('a,b')('c'), false)
  assert.equal(!!makeMap('a,b', true)('A'), true)
})

test('titleCase 与 camelCase 转换命名', () => {
  assert.equal(titleCase('hello world'), 'Hello World')
  assert.equal(camelCase('a_b_c'), 'aBC')
})

test('isNumberStr 连续调用结果稳定（全局正则不应残留 lastIndex）', () => {
  assert.equal(isNumberStr('12.5'), true)
  assert.equal(isNumberStr('12.5'), true)
  assert.equal(isNumberStr('1a'), false)
  assert.equal(isNumberStr('1a'), false)
})

test('getQueryObject 解析指定 url 的查询参数', () => {
  assert.deepEqual(getQueryObject('http://x/?page=2&size=10'), { page: '2', size: '10' })
})
