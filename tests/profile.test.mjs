// SPDX-License-Identifier: MIT
import test from 'node:test'
import assert from 'node:assert/strict'
import {
  Profile, asAddress, checkScript, navigationTarget, readProfile, userAgent, validAddress, validAgent
} from '../feature/browser_core/src/main/ets/viapad/Profile.ets'
import { parseScript } from '../feature/browser_core/src/main/ets/viapad/UserScripts.ets'
import { FilterEngine } from '../feature/browser_core/src/main/ets/viapad/Filters.ets'

function sample() {
  const profile = new Profile()
  profile.bookmarks = [
    { id: 'b-1', title: '阅读', url: 'https://news.example.org/a?b=1#c', iconUrl: '',
      parentId: '', isFolder: false, createdAt: 10, updatedAt: 20, sortOrder: 0 },
    { id: 'b-2', title: '本地', url: 'http://[::1]:8080/', iconUrl: '',
      parentId: '', isFolder: false, createdAt: 30, updatedAt: 30, sortOrder: 1 }
  ]
  profile.scripts = [
    parseScript('// @name 阅读\n// @match *.example.org\nwindow.read = true', 'js', 's_1'),
    parseScript('html { color: #123 }', 'css', 's_2')
  ]
  profile.scripts[0].enabled = true
  profile.lists = [
    { id: 'local', name: '本地', url: '', text: '##.banner\n||ads.example.org^', enabled: true, updated: 40 },
    { id: 'remote', name: '订阅', url: 'https://example.org/rules.txt', text: '@@||ads.example.org^',
      enabled: false, updated: 50 }
  ]
  profile.allowHosts = ['news.example.org', '[::1]']
  profile.agent = 'desktop'
  profile.sites = [{ host: 'news.example.org', agent: 'mobile' }, { host: '[::1]', agent: 'Cygnus/1' }]
  profile.dark = true
  profile.background = '#aBc123'
  profile.wallpaper = 'file:///example/wall.jpg'
  return profile
}

test('新建配置、重启和空备份都不产生拦截、元素隐藏或订阅', () => {
  const profile = new Profile()
  assert.deepEqual(profile.bookmarks, [])
  assert.deepEqual(profile.scripts, [])
  assert.deepEqual(profile.allowHosts, [])
  assert.equal(profile.mode('example.org'), 'desktop')
  for (const current of [profile, readProfile(JSON.stringify(profile), false), readProfile(profile.backup(), true)]) {
    assert.deepEqual(current.lists, [])
    assert.deepEqual(current.rules(), [])
    const engine = new FilterEngine(current.rules())
    assert.equal(engine.count, 0)
    assert.equal(engine.blocked('https://ads.example.org/a.js', 'https://example.org/', []), false)
    assert.deepEqual(engine.selectors('https://example.org/', []), [])
  }
})

test('旧版列表被用户编辑后，即使保留原标识或手动修改了备份也会保留', () => {
  for (const updated of [0, 1]) {
    const data = sample()
    const changed = { ...data.lists[0], id: 'starter', updated, text: '##.' + 'x'.repeat(353) }
    data.lists.unshift(changed)
    for (const external of [true, false]) {
      assert.deepEqual(readProfile(data.backup(), external).lists, data.lists)
    }
  }
})

test('用户主动添加、停用、删除规则后，URL 与隐藏选择器一起生效或失效', () => {
  const profile = new Profile()
  const page = 'https://example.org/'
  const asset = 'https://ads.example.org/ad.js'
  profile.lists = [sample().lists[0]]
  const engine = new FilterEngine(profile.rules())
  assert.equal(engine.blocked(asset, page, []), true)
  assert.deepEqual(engine.selectors(page, []), ['.banner'])
  profile.lists[0].enabled = false
  assert.equal(new FilterEngine(profile.rules()).count, 0)
  profile.lists = []
  assert.deepEqual(readProfile(profile.backup(), false).lists, [])
})

test('复制保留未修改的规则列表，启停只影响参与拦截的文本', () => {
  const original = sample()
  const next = original.copy()
  assert.notEqual(next, original)
  assert.deepEqual(next, original)
  assert.equal(next.lists, original.lists)
  next.lists = next.lists.map(list => ({ ...list, enabled: !list.enabled }))
  assert.deepEqual(original.rules(), [original.lists[0].text])
  assert.deepEqual(next.rules(), [next.lists[1].text])
  next.lists = []
  assert.deepEqual(next.rules(), [])
  assert.deepEqual(readProfile(next.backup(), true).lists, [])
})

test('本地重启保留壁纸与脚本开关，外部备份恢复保留内容但关闭全部脚本', () => {
  const profile = sample()
  const local = JSON.stringify(profile)
  const reopened = readProfile(local, false)
  assert.ok(reopened instanceof Profile)
  assert.deepEqual(reopened, profile)
  const backup = profile.backup()
  assert.ok(!backup.includes(profile.wallpaper))
  assert.equal(JSON.stringify(profile), local)
  assert.equal(JSON.parse(backup).scripts[0].enabled, true)
  const restored = readProfile(backup, true)
  assert.deepEqual(restored, readProfile(local, true))
  assert.deepEqual(restored.bookmarks, profile.bookmarks)
  assert.deepEqual(restored.scripts, profile.scripts.map(script => ({ ...script, enabled: false })))
  assert.deepEqual(restored.lists, profile.lists)
  assert.deepEqual(restored.allowHosts, profile.allowHosts)
  assert.deepEqual(restored.sites, profile.sites)
  assert.equal(restored.wallpaper, '')
  assert.equal(restored.background, profile.background)
  assert.equal(restored.dark, true)
  assert.equal(restored.mode('news.example.org'), 'mobile')
  assert.deepEqual(readProfile(restored.backup(), true), restored)
})

test('仅变化的已启用脚本才需要重建普通网页，停用项编辑不会造成刷新', () => {
  const original = sample()
  const next = original.copy()
  assert.equal(original.injectionChanged(next), false)
  next.scripts = [original.scripts[0], { ...original.scripts[1], source: 'body {}' }]
  assert.equal(original.injectionChanged(next), false)
  next.scripts = [original.scripts[0]]
  assert.equal(original.injectionChanged(next), false)
  next.scripts = [{ ...original.scripts[0], source: 'console.log(1)' }]
  assert.equal(original.injectionChanged(next), true)
  next.scripts = []
  assert.equal(original.injectionChanged(next), true)
  assert.equal(next.injectionChanged(original), true)
})

test('只接纳已知字段，重建书签排序并忽略外部图标和附加字段', () => {
  const data = sample()
  data.bookmarks[0].iconUrl = 'https://unrelated.example.org/icon.png'
  data.bookmarks[0].sortOrder = 900
  data.bookmarks[0].extra = 'x'
  data.scripts[1].other = true
  data.unrelated = true
  const clean = readProfile(JSON.stringify(data), true)
  assert.deepEqual(clean.bookmarks, sample().bookmarks)
  assert.equal(Object.hasOwn(clean, 'unrelated'), false)
  assert.equal(Object.hasOwn(clean.scripts[1], 'other'), false)
})

test('拒绝损坏、版本不符、类型错误及缺失字段的备份', () => {
  for (const text of ['{', 'null', '[]', '{}']) assert.throws(() => readProfile(text, true))
  for (const field of ['bookmarks', 'scripts', 'lists', 'allowHosts', 'sites']) {
    const data = sample()
    delete data[field]
    assert.throws(() => readProfile(JSON.stringify(data), true), field)
  }
  for (const patch of [{ version: 2 }, { dark: 1 }, { agent: '' }, { wallpaper: null },
    { background: '#GGGGGG' }, { sites: {} }, { lists: [null] }, { bookmarks: [null] }]) {
    assert.throws(() => readProfile(JSON.stringify({ ...sample(), ...patch }), true), JSON.stringify(patch))
  }
})

test('重复标识、错误书签、非 HTTPS 订阅、无效站点与 UA 均使整次导入失败', () => {
  for (const collection of ['bookmarks', 'scripts', 'lists', 'allowHosts', 'sites']) {
    const data = sample()
    data[collection].push(data[collection][0])
    assert.throws(() => readProfile(JSON.stringify(data), true), collection)
  }
  for (const [field, patch] of [
    ['bookmarks', { id: '../item' }], ['bookmarks', { title: '  ' }], ['bookmarks', { isFolder: true }],
    ['bookmarks', { url: 'file:///doc.html' }], ['bookmarks', { createdAt: '123' }],
    ['scripts', { id: '' }], ['scripts', { matches: ['not a host'] }], ['scripts', { enabled: 'true' }],
    ['lists', { url: 'http://example.org/rules.txt' }], ['lists', { url: 'https://name@example.org/list' }],
    ['lists', { text: '\n' }], ['lists', { updated: null }], ['lists', { enabled: 1 }],
    ['sites', { host: 'EXAMPLE.org' }], ['sites', { host: 'site.org:80' }], ['sites', { agent: 'foo\r\nbar' }]
  ]) {
    const data = sample()
    Object.assign(data[field].at(-1), patch)
    assert.throws(() => readProfile(JSON.stringify(data), true), field + JSON.stringify(patch))
  }
  for (const host of ['https://example.org', 'example.org/path', '', 'site.org:80']) {
    const data = sample()
    data.allowHosts.push(host)
    assert.throws(() => readProfile(JSON.stringify(data), true), host)
  }
})

test('脚本校验覆盖类型、执行阶段、匹配范围和正文大小边界', () => {
  const item = sample().scripts[0]
  const max = 'x'.repeat(1024 * 1024)
  assert.doesNotThrow(() => checkScript({ ...item, source: max }))
  for (const patch of [{ name: ' ' }, { source: ' ' }, { source: max + 'x' }, { runAt: 'anytime' },
    { kind: 'html' }, { enabled: 1 }, { matches: [] }, { matches: ['*.example.org', 'file:///*'] },
    { matches: Array(257).fill('*') }, { matches: [null] }, { matches: ['example.org/' + 'x'.repeat(1024)] }]) {
    assert.throws(() => checkScript({ ...item, ...patch }))
  }
})

test('站点 UA 仅覆盖精确主机，内置模式沿用内核版本，自定义 UA 原样返回', () => {
  const profile = sample()
  assert.equal(profile.mode('news.example.org'), 'mobile')
  assert.equal(profile.mode('m.news.example.org'), 'desktop')
  assert.equal(profile.mode('[::1]'), 'Cygnus/1')
  profile.agent = 'Custom/1.0'
  assert.equal(profile.mode('example.org'), 'Custom/1.0')
  assert.equal(profile.mode('news.example.org'), 'mobile')
  const original = 'Mozilla/5.0 (Tablet) Chrome/138.0.1.42 Mobile Safari/537.36'
  const desktop = userAgent('desktop', original)
  const mobile = userAgent('mobile', original)
  assert.match(desktop, /Chrome\/138\.0\.1\.42/)
  assert.doesNotMatch(desktop, /Mobile/)
  assert.match(mobile, /Chrome\/138\.0\.1\.42.*Mobile/)
  assert.match(userAgent('desktop', ''), /Chrome\/\d+/)
  assert.equal(userAgent('Custom/1.0', original), 'Custom/1.0')
  assert.ok(validAgent('x'.repeat(512)))
  for (const ua of [null, '', ' ', 'a\rb', 'x\ny', 'x\x00y', 'x'.repeat(513)]) {
    assert.equal(validAgent(ua), false)
  }
})

test('地址栏区分关键词和 HTTP(S) 地址，识别裸域名、端口、IPv6 及本地开发站点', () => {
  const search = 'https://search.example.org/?q='
  for (const input of ['example.org', '例子.测试/路径', 'localhost:8080/a', '127.0.0.1:9000',
    '[2001:db8::1]:8000/path', 'devbox:3000?q=1', 'example.org/?next=a%2Fb#top']) {
    assert.equal(asAddress('  ' + input + '  '), 'https://' + input)
    assert.equal(navigationTarget(input, search), 'https://' + input)
  }
  for (const input of ['http://host:65535/a', 'https://site.org:443/path?x=@test', 'http://[::1]/']) {
    assert.ok(validAddress(input))
    assert.equal(navigationTarget(input, search), input)
  }
  for (const input of ['鸿蒙 浏览器 + 书签', '天气', 'a & b', 'example.org 使用说明']) {
    assert.equal(navigationTarget(' ' + input + ' ', search), search + encodeURIComponent(input))
  }
  assert.equal(navigationTarget('  ', search), '')
  for (const input of ['https://', 'https://site.org:', 'http://site.org:65536', 'https://host name/',
    'https://example.org@other.org', 'http://example.org\\other']) {
    assert.equal(validAddress(input), false, input)
    assert.equal(navigationTarget(input, search), '', input)
  }
  for (const input of ['file:///tmp/page.html', 'data:text/plain,abc', 'javascript:void(0)']) {
    assert.equal(validAddress(input), false)
    assert.equal(asAddress(input), '')
    assert.equal(navigationTarget(input, search), '')
  }
  for (const input of ['custom://app/path', 'mailto:name@example.org', 'blob:https://foo.test/1']) {
    assert.equal(navigationTarget(input, search), '')
  }
})

test('无效主机不能作为书签地址或进入站点白名单及 UA 记忆', () => {
  for (const host of ['example|org', 'example\x00.org', 'foo%2Fbar', '[abc]', '[::::]', '1.2.3.500']) {
    const url = 'https://' + host + '/'
    assert.equal(validAddress(url), false, host)
    const data = sample()
    data.allowHosts = [host]
    assert.throws(() => readProfile(JSON.stringify(data), true), host)
    data.allowHosts = []
    data.sites = [{ host, agent: 'mobile' }]
    assert.throws(() => readProfile(JSON.stringify(data), true), host)
  }
})
