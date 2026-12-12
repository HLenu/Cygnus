// SPDX-License-Identifier: MIT
import test from 'node:test'
import assert from 'node:assert/strict'
import { FilterEngine, hostOf } from '../feature/browser_core/src/main/ets/viapad/Filters.ets'

const page = 'https://news.example.org/read/12'
const ad = 'https://cdn.ads.example.com/pixel.js'
const filter = (...lists) => new FilterEngine(lists)

test('HTTP 主机去掉端口、用户信息和尾点，保留 IPv6 地址边界', () => {
  assert.equal(hostOf('HTTPS://User:password@News.Example.ORG.:8443/a?b#c'), 'news.example.org')
  assert.equal(hostOf('http://[2001:DB8::1]:8080/'), '[2001:db8::1]')
  assert.equal(hostOf('https://example.net?item=1'), 'example.net')
  for (const url of ['file:///a', 'data:text/html,x', 'about:blank', 'https://', 'https://:8080/x', 'http://host:bad/']) {
    assert.equal(hostOf(url), '')
  }
})

test('域名锚点匹配子域，排除相似域名、凭据、路径和非 HTTP 资源', () => {
  const rules = filter('\uFEFF[Adblock Plus 2.0]\r\n! title\r\n ||Ads.Example.COM^ \r\n')
  assert.equal(rules.count, 1)
  for (const url of [ad, 'https://ads.example.com', 'http://ADS.example.com:80/a', 'https://user@ads.example.com.?p=1']) {
    assert.equal(rules.blocked(url, page, []), true, url)
  }
  for (const url of ['https://notads.example.com', 'https://ads.example.com.fake/test',
    'https://ads.example.com@other.net/', 'https://safe.example.com/ads.example.com/pixel.js',
    'data:text/raw,https://ads.example.com', 'https://safe.net/?next=https://ads.example.com/']) {
    assert.equal(rules.blocked(url, page, []), false, url)
  }
})

test('通配主机和路径、左右锚点、字面量与 ABP 分隔符', () => {
  const rules = filter('||cdn-*.com/banner/*/track^.gif|\n|https://site.net/ad.js|\n/pixel^\n/ad[1].js\n*metrics*log.js|')
  for (const url of ['https://cdn-one.com/banner/2/track?.gif', 'https://site.net/AD.js',
    'http://a.org/pixel', 'http://a.org/pixel?id=ab', 'http://a.org/ad[1].js', 'https://a.org/metrics/a/b/log.js']) {
    assert.equal(rules.blocked(url, page, []), true, url)
  }
  for (const url of ['https://site.net/ad.js?q=1', 'https://safe.org/https://site.net/ad.js',
    'https://safe.org/cdn-one.com/banner/2/track?.gif', 'https://a.org/ad1.js', 'http://a.org/pixel.png',
    'https://a.org/pixel-test', 'https://a.org/pixel_abc', 'https://a.org/pixel%20', 'https://a.org/metrics/log.js.map']) {
    assert.equal(rules.blocked(url, page, []), false, url)
  }
})

test('类型、大小写、发起站点正反限定与请求头提供的类型', () => {
  const rules = filter('||assets.net/Campaign*$script,image,match-case,domain=example.org|example.cn|~paid.example.org',
    '||beacon.net^$~stylesheet,~image', '||video.net^$media', '||frame.net^$subdocument', '||json.net^$xmlhttprequest')
  const asset = 'https://assets.net/Campaign.js?file=a.css'
  assert.ok(rules.blocked(asset, page, []))
  assert.ok(rules.blocked('https://assets.net/Campaign.JPG#view', 'https://example.cn/', []))
  assert.ok(!rules.blocked(asset.toLowerCase(), page, []))
  assert.ok(!rules.blocked(asset, 'https://paid.example.org/', []))
  assert.ok(!rules.blocked(asset, 'https://notexample.org/', []))
  assert.ok(!rules.blocked(asset, page, [], 'font'))
  assert.ok(!rules.blocked('https://beacon.net/raw', page, [], 'style'))
  assert.ok(!rules.blocked('https://beacon.net/1.gif', page, []))
  assert.ok(rules.blocked('https://beacon.net/1.js', page, []))
  assert.ok(rules.blocked('https://video.net/raw', page, [], 'video'))
  assert.ok(rules.blocked('https://frame.net/raw', page, [], 'iframe'))
  assert.ok(rules.blocked('https://json.net/raw', page, [], 'xhr'))
})

test('第一方与第三方限定对常见二级后缀和 IP 区分站点', () => {
  const rules = filter('/track$third-party', '/local$~third-party')
  assert.ok(!rules.blocked('https://cdn.example.org/track', page, []))
  assert.ok(rules.blocked('https://cdn.example.org/local', page, []))
  assert.ok(rules.blocked('https://cdn.a.com.cn/track', 'https://b.com.cn/', []))
  assert.ok(!rules.blocked('https://a.b.co.uk/track', 'https://b.co.uk/', []))
  assert.ok(rules.blocked('https://192.0.2.1/track', 'https://198.51.100.1/', []))
})

test('不同列表中 @@ 请求例外优先，只有显式 document 例外整页放行', () => {
  const block = '||ads.example.com^\n##.ad'
  const allow = '@@||ads.example.com/pixel.js$domain=example.org\n@@||news.example.org^\n@@||reader.net^$document'
  for (const rules of [filter(block, allow), filter(allow, block)]) {
    assert.ok(!rules.blocked(ad, page, []))
    assert.ok(rules.blocked(ad, 'https://outside.net/', []))
    assert.ok(rules.blocked('https://ads.example.com/banner.jpg', page, []))
    assert.ok(!rules.blocked(ad, 'https://reader.net/article', []))
    assert.deepEqual(rules.selectors('https://reader.net/article', []), [])
    assert.deepEqual(rules.selectors(page, []), ['.ad'])
  }
})

test('精确主机白名单同一时刻阻止网络过滤和 CSS 隐藏，移除后恢复', () => {
  const rules = filter('||ads.example.com^\n##.advert')
  const hosts = [hostOf(page)]
  assert.ok(!rules.blocked(ad, page, hosts))
  assert.deepEqual(rules.selectors(page, hosts), [])
  assert.ok(rules.blocked(ad, 'https://sub.news.example.org/', hosts))
  assert.ok(rules.blocked(ad, page, ['ads.example.com']))
  hosts.pop()
  assert.ok(rules.blocked(ad, page, hosts))
  assert.deepEqual(rules.selectors(page, hosts), ['.advert'])
})

test('元素隐藏支持全局、正反域名、例外、去重和属性选择器', () => {
  const rules = filter('##.generic\nexample.org,other.org,~clean.example.org##div[id^="sponsor"]\n~news.example.org###notice',
    'news.example.org#@#.generic\nother.org##.generic\nnews.example.org##.sidebar .card:first-child')
  assert.deepEqual(rules.selectors(page, []).sort(), ['.sidebar .card:first-child', 'div[id^="sponsor"]'])
  assert.deepEqual(rules.selectors('https://clean.example.org/', []).sort(), ['#notice', '.generic'])
  assert.deepEqual(rules.selectors('https://other.org/', []).sort(), ['#notice', '.generic', 'div[id^="sponsor"]'])
  assert.deepEqual(rules.selectors('about:blank', []), [])
})

test('隐藏例外不放行网络请求，generichide 保留站点专用规则', () => {
  const rules = filter('##.generic\nexample.org##.sponsor\n||ads.example.com^',
    '@@||news.example.org^$generichide\n@@||clean.example.org^$elemhide')
  assert.deepEqual(rules.selectors(page, []), ['.sponsor'])
  assert.deepEqual(rules.selectors('https://clean.example.org/', []), [])
  assert.ok(rules.blocked(ad, page, []))
})

test('跳过未实现的选项、正则、脚本片段、畸形域名和样式声明，避免扩大匹配', () => {
  const rules = filter('! title\n[Adblock Plus]\n||ads.example.com^$redirect=noop\n/^a.*$/\n##+js(abort-on-property-read,foo)',
    '##.x{color:red}\nexample.org#?#.ad\n||ads.example.com^$domain=example.org|\n##\n||\n@@\n# comment')
  assert.equal(rules.count, 0)
  assert.ok(!rules.blocked(ad, page, []))
  assert.deepEqual(rules.selectors(page, []), [])
})
