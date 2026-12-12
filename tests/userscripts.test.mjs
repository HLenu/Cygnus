// SPDX-License-Identifier: MIT
import assert from 'node:assert/strict'
import test from 'node:test'
import { createContext, runInContext } from 'node:vm'
import {
  exportScript, injectionCode, isValidMatch, matchesUrl, parseScript
} from '../feature/browser_core/src/main/ets/viapad/UserScripts.ets'

const sample = [
  '// ==UserScript==',
  '// @name 阅读模式',
  '// @license MIT',
  '// @match https://*.example.org/read/*',
  '// @match http://localhost:8000/*',
  '// @match https://*.example.org/read/*',
  '// @run-at document-idle',
  '// ==/UserScript==',
  'window.read = true;',
  '// @match evil.test'
].join('\r\n')

test('metadata reads a BOM, CRLF, multiple matches and only the initial header', () => {
  const item = parseScript('\uFEFF' + sample, 'js', '1')
  assert.deepEqual(item, {
    id: '1', kind: 'js', source: sample, name: '阅读模式',
    matches: ['https://*.example.org/read/*', 'http://localhost:8000/*'],
    runAt: 'document-idle', enabled: false
  })
  assert.equal(injectionCode(item), '')
  assert.throws(() => parseScript(sample, 'txt', '2'))
  assert.throws(() => parseScript('// ==UserScript==\n// @match site.org\n1;', 'js', '3'), /结束标记/)
})

test('plain files and shorthand metadata get predictable defaults', () => {
  const js = parseScript('const n = 0;', 'js', '1')
  assert.equal(js.runAt, 'document-end')
  assert.deepEqual(js.matches, ['*://*/*'])
  const css = parseScript('body { color: red; }', 'css', '2')
  assert.equal(css.runAt, 'document-start')
  const short = parseScript('// @name abc\n// @match test.org\n// @run-at later\n1;', 'js', '3')
  assert.equal(short.name, 'abc')
  assert.deepEqual(short.matches, ['test.org'])
  assert.equal(short.runAt, 'document-end')
  const invalid = parseScript('// @match\n// @match javascript:*\n1;', 'js', '4')
  invalid.enabled = true
  assert.equal(injectionCode(invalid), '')
})

test('edited JS and CSS metadata round-trip without duplication or changing the body', () => {
  const js = parseScript(sample, 'js', '1')
  js.name = '阅读模式 v2'
  js.matches = ['*.example.org', 'https://example.net/read/*']
  js.runAt = 'document-start'
  const text = exportScript(js)
  assert.match(text, /@license MIT/)
  assert.ok(text.endsWith('window.read = true;\r\n// @match evil.test'))
  assert.deepEqual(parseScript(text, 'js', '1'), { ...js, source: text })
  assert.equal(exportScript(parseScript(text, 'js', '1')), text)
  const css = parseScript('body { color: blue }', 'css', '2')
  const styleText = exportScript(css)
  assert.equal(styleText.match(/\*\//g).length, 1)
  assert.deepEqual(parseScript(styleText, 'css', '2'), { ...css, source: styleText })
})

// Run each returned string as a separate script, as ArkWeb does for each ScriptItem.
function page(url) {
  const styles = []
  const errors = []
  const queue = []
  const context = createContext({
    location: new URL(url),
    document: {
      createElement: tag => ({ tag }),
      documentElement: { appendChild: element => styles.push(element) }
    },
    console: { warn: (...args) => errors.push(args) },
    requestIdleCallback: fn => queue.push(fn),
    setTimeout: fn => queue.push(fn)
  })
  context.window = context
  context.top = context
  const inject = script => runInContext(injectionCode({ ...script, enabled: true }), context, { timeout: 1000 })
  return { context, inject, styles, errors, queue }
}

test('ArkTS and injected JS agree on host boundaries, URL scheme, port and path', () => {
  for (const [pattern, url, result] of [
    ['example.org', 'https://EXAMPLE.org', true],
    ['example.org', 'https://m.example.org/', false],
    ['*.example.org', 'https://example.org:9000/', true],
    ['*.example.org', 'http://a.b.example.org/x?q=1', true],
    ['*.example.org', 'https://notexample.org', false],
    ['*.example.org', 'https://example.org.more.test', false],
    ['*.example.org', 'https://example.org@evil.test/', false],
    ['https://*.example.org/*', 'http://a.example.org/', false],
    ['*://localhost:8080/*', 'http://localhost:8008/', false],
    ['http://[::1]:80/*', 'http://[::1]/', true],
    ['*://*/a/*/c?sort=*', 'https://site.org/a/b/c?sort=new#top', true],
    ['*://*/a/*/c?sort=*', 'https://site.org/A/b/c?sort=new', false],
    ['*://*/a/*/c?sort=*', 'https://site.org/a/b/c_sort=new', false],
    ['example.org/a.b+(1)', 'https://example.org/a.b+(1)#fragment', true],
    ['example.org/a.b+(1)', 'https://example.org/axb1', false],
    ['<all_urls>', 'file:///tmp/sample.html', false],
    ['*', 'about:blank', false]
  ]) {
    assert.ok(isValidMatch(pattern), pattern)
    assert.equal(matchesUrl(pattern, url), result, pattern + ' → ' + url)
    const { context, inject } = page(url)
    inject(parseScript('// @match ' + pattern + '\nwindow.ok = true;', 'js', '1'))
    assert.equal(Boolean(context.ok), result, pattern + ' → ' + url)
  }
  for (const invalid of ['', 'https://', 'foo.*.org', 'foo*.org', 'javascript:*', 'https://a.org:72000/']) {
    assert.equal(isValidMatch(invalid), false)
    assert.equal(matchesUrl(invalid, 'https://a.org/'), false)
  }
})

test('idle injection skips iframes, rechecks a changed location and supports the timer fallback', () => {
  const js = parseScript(sample, 'js', '1')
  const { context, queue, inject } = page('https://example.org/read/1')
  context.top = {}
  inject(js)
  assert.equal(queue.length, 0)
  context.top = context
  inject(js)
  assert.equal(context.read, undefined)
  context.location = new URL('https://example.org/other')
  queue.shift()()
  assert.equal(context.read, undefined)
  context.location = new URL('http://localhost:8000/')
  delete context.requestIdleCallback
  inject(js)
  queue.shift()()
  assert.equal(context.read, true)
})

test('CSS is inserted as literal text into the root before head exists', () => {
  const css = 'a::after { content: "a quote and a )"; }\n/* </style> */'
  const source = '/* ==UserStyle==\n * @name Test\n * @match *.example.org\n==/UserStyle== */\n' + css
  const item = parseScript(source, 'css', '1')
  assert.equal(item.name, 'Test')
  assert.deepEqual(item.matches, ['*.example.org'])
  const { inject, styles } = page('https://example.org/')
  inject(item)
  assert.equal(styles[0].tag, 'style')
  assert.equal(styles[0].textContent, css)
})

test('very early CSS waits for the document root', () => {
  const { context, inject, styles } = page('https://site.org/')
  const root = context.document.documentElement
  let ready
  context.document.documentElement = null
  context.document.addEventListener = (name, fn) => { if (name === 'DOMContentLoaded') ready = fn }
  inject(parseScript('body { color: red }', 'css', '1'))
  assert.equal(styles.length, 0)
  context.document.documentElement = root
  ready()
  assert.equal(styles.length, 1)
})

test('runtime exceptions and rejected promises in separate JS items do not break later items', async () => {
  const { context, inject, errors } = page('https://site.org/')
  inject(parseScript('throw new Error("sync")', 'js', '1'))
  inject(parseScript('await Promise.reject(new Error("async"))', 'js', '2'))
  assert.throws(() => inject(parseScript('invalid = ;', 'js', '3')), { name: 'SyntaxError' })
  inject(parseScript('window.ok = 42 // line comment', 'js', '4'))
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(context.ok, 42)
  assert.equal(errors.length, 2)
  assert.deepEqual(errors.map(warning => warning[1].message), ['sync', 'async'])
})
