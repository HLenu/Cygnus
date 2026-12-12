// SPDX-License-Identifier: MIT
import test from 'node:test'
import assert from 'node:assert/strict'
import { runInNewContext } from 'node:vm'
import { hidingBatches, hidingCode, mediaProbe, PageMedia } from '../feature/browser_core/src/main/ets/viapad/PageTools.ets'

test('相邻选择器相互独立，旧页面的异步样式不会落到其它主机', () => {
  const added = []
  const document = {
    getElementById: id => added.find(item => item.id === id),
    createElement: () => ({}),
    head: { appendChild: element => added.push(element) }
  }
  const code = hidingCode('a.example', ['.banner', '[title="quoted"]'])
  runInNewContext(code, { location: { hostname: 'b.example' }, document })
  assert.equal(added.length, 0)
  const ctx = { location: { hostname: 'a.example' }, document }
  runInNewContext(code, ctx)
  assert.equal(added[0].textContent, '.banner{display:none!important}\n[title="quoted"]{display:none!important}')
  runInNewContext(hidingCode('a.example', []), ctx)
  assert.equal(added.length, 1)
  assert.equal(added[0].textContent, '')
})

test('冷启动文档无根节点时延后应用元素隐藏规则，并复查目标主机', () => {
  let pending
  const nodes = []
  const document = {
    getElementById: () => null,
    createElement: () => ({}),
    addEventListener(name, run, options) {
      assert.equal(name, 'DOMContentLoaded')
      assert.equal(options.once, true)
      pending = run
    }
  }
  const location = { hostname: 'site.test' }
  runInNewContext(hidingCode('site.test', ['.banner']), { location, document })
  assert.equal(nodes.length, 0)
  document.head = { appendChild: element => nodes.push(element) }
  location.hostname = 'other.test'
  pending()
  assert.equal(nodes.length, 0)
  location.hostname = 'site.test'
  pending()
  assert.equal(nodes[0].textContent, '.banner{display:none!important}')
})

test('资源嗅探合并 DOM、Performance 与网络请求，去重并排除非 HTTP(S) 链接', () => {
  const document = {
    querySelectorAll: () => [
      { currentSrc: 'https://cdn.test/play?id=4', src: 'blob:https://example.org/123',
        poster: 'https://cdn.test/cover', closest: () => ({ localName: 'video' }) },
      { src: 'https://cdn.test/audio', closest: () => ({ localName: 'audio' }) },
      { src: 'data:image/png;base64,', closest: () => null }
    ]
  }
  const performance = { getEntriesByType: () => [
    { name: 'https://cdn.test/play?id=4', initiatorType: 'video' },
    { name: 'https://cdn.test/music.m3u8?key=123', initiatorType: 'fetch' },
    { name: 'https://cdn.test/main.js', initiatorType: 'script' }
  ] }
  const media = new PageMedia()
  media.add('https://cdn.test/cover', 'image')
  media.add('https://cdn.test/photo.WEBP?width=10')
  media.add('file:///photo.webp')
  assert.deepEqual(media.snapshot(runInNewContext(mediaProbe(), {document, performance})), [
    { url: 'https://cdn.test/play?id=4', kind: '视频' },
    { url: 'https://cdn.test/audio', kind: '音频' },
    { url: 'https://cdn.test/music.m3u8?key=123', kind: '视频' },
    { url: 'https://cdn.test/cover', kind: '图片' },
    { url: 'https://cdn.test/photo.WEBP?width=10', kind: '图片' }
  ])
})

test('资源集合限制数量，页面间相互独立', () => {
  const page = new PageMedia()
  for (let i = 0; i < 510; ++i) page.add('https://img.test/' + i + '.png')
  assert.equal(page.snapshot('[]').length, 500)
  assert.equal(new PageMedia().snapshot('[]').length, 0)
})

test('兼容 ArkWeb 对脚本返回字符串的二次 JSON 编码', () => {
  const item = { kind: 'video', url: 'http://127.0.0.1:18943/clip.mp4' }
  assert.deepEqual(new PageMedia().snapshot(JSON.stringify(JSON.stringify([item]))),
    [{ kind: '视频', url: item.url }])
})

test('大列表分片只占用独立的 style 节点，首尾选择器都生效且重复执行幂等', () => {
  const nodes = new Map()
  const document = {getElementById: id => nodes.get(id), createElement: () => ({}),
    head: {appendChild(item) { nodes.set(item.id, item) }}}
  const selectors = Array.from({length: 14000}, (_, i) => '.ad-' + i)
  const batches = hidingBatches('example.org', selectors)
  assert.ok(batches.length > 1)
  for (let i = 0; i < 2; i++) for (const batch of batches) {
    assert.ok(batch.length < 17000)
    runInNewContext(batch, {location: {hostname: 'example.org'}, document})
  }
  assert.equal(nodes.size, batches.length)
  const css = Array.from(nodes.values()).map(v => v.textContent).join('\n')
  assert.equal(css, selectors.map(s => s + '{display:none!important}').join('\n'))
})
