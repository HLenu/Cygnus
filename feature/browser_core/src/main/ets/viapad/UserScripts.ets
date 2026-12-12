// SPDX-License-Identifier: MIT
export interface UserScript {
  id: string
  name: string
  kind: string
  source: string
  matches: string[]
  runAt: string
  enabled: boolean
}

// 只读取开头的元数据，避免正文中的示例或注释意外扩大注入范围。
function headerOf(source: string): string {
  const formal: RegExpMatchArray | null = source.match(
    /^\s*(?:\/\/|\/\*)\s*==User(Script|Style)==[\s\S]*?==\/User\1==[ \t]*(?:\*\/)?[ \t]*(?:\r?\n|$)/i)
  if (formal) {
    return formal[0]
  }
  const short: RegExpMatchArray | null = source.match(/^(?:[ \t]*\/\/[ \t]*@[\w-]+[^\r\n]*(?:\r?\n|$))+/)
  return short ? short[0] : ''
}

function directives(header: string): string[] {
  return header.split(/\r?\n/).map((line: string): string => line.trim().replace(/^(?:\/\/|\*)\s*/, ''))
    .filter((line: string): boolean => line.startsWith('@'))
}

export function parseScript(source: string, kind: string, id: string): UserScript {
  if (kind !== 'js' && kind !== 'css') {
    throw new Error('只支持 JS 和 CSS')
  }
  const text: string = source.replace(/^\uFEFF/, '')
  const header: string = headerOf(text)
  if (!header && /^\s*(?:\/\/|\/\*)\s*==User(Script|Style)==/i.test(text)) {
    throw new Error('脚本元数据缺少结束标记')
  }
  const matches: string[] = []
  let name: string = kind === 'css' ? '新样式' : '新脚本'
  let runAt: string = kind === 'css' ? 'document-start' : 'document-end'
  for (const line of directives(header)) {
    const key: string = line.split(/\s/, 1)[0]
    const value: string = line.slice(key.length).trim().replace(/\*\\\//g, '*/')
    if (key === '@name' && value.length > 0) {
      name = value
    } else if (key === '@match' && !matches.includes(value)) {
      matches.push(value)
    } else if (key === '@run-at' && /^document-(start|end|idle)$/.test(value)) {
      runAt = value
    }
  }
  if (matches.length === 0) {
    matches.push('*://*/*')
  }
  return { id, name, kind, source: text, matches, runAt, enabled: false }
}

// 保留未识别的元数据（如作者与许可证），导出时把界面编辑过的字段同步到文件。
export function exportScript(script: UserScript): string {
  const header: string = headerOf(script.source)
  const lines: string[] = ['@name ' + script.name.replace(/[\r\n]+/g, ' ')]
  for (const match of script.matches) {
    lines.push('@match ' + match.replace(/[\r\n]+/g, ' '))
  }
  lines.push('@run-at ' + script.runAt)
  for (const directive of directives(header)) {
    if (!/^@(name|match|run-at)(\s|$)/.test(directive)) {
      lines.push(directive)
    }
  }
  const body: string = script.source.slice(header.length)
  if (script.kind === 'css') {
    // 全域匹配中的星号和斜杠不能提前结束 CSS 注释。
    return '/* ==UserStyle==\n' + lines.join('\n').replace(/\*\//g, '*\\/') + '\n==/UserStyle== */\n' + body
  }
  return '// ==UserScript==\n// ' + lines.join('\n// ') + '\n// ==/UserScript==\n' + body
}

function literal(text: string): string {
  return text.replace(/[$.*+?^{}()|[\]\\]/g, '\\$&')
}

// 每个中间片段只取最早的匹配。前瞻锁定游标，避免多个通配符在长 URL 上反复回溯。
function globPath(path: string): string {
  const parts: string[] = path.replace(/\*+/g, '*').split('*')
  let pattern: string = literal(parts[0])
  for (let i: number = 1; i < parts.length - 1; i++) {
    pattern += '(?=(.*?' + literal(parts[i]) + '))\\' + i.toString()
  }
  if (parts.length > 1) {
    pattern += '.*' + literal(parts[parts.length - 1])
  }
  return pattern
}

// ArkTS 与网页共用同一条编译结果。匹配输入为 scheme://小写主机:实际端口/路径?查询。
function compileMatch(pattern: string): string {
  const value: string = pattern.trim() === '<all_urls>' ? '*' : pattern.trim()
  const parts: RegExpMatchArray | null = value.match(
    /^(?:(https?|\*):\/\/)?(\*|(?:\*\.)?[\w-]+(?:\.[\w-]+)*|\[[\da-f:.]+\])(?::(\d{1,5}))?(\/[^\s#]*)?$/i)
  if (!parts || Number(parts[3]) > 65535) {
    return ''
  }
  const protocol: string = !parts[1] || parts[1] === '*' ? 'https?' : parts[1].toLowerCase()
  const host: string = parts[2].toLowerCase()
  let hostPattern: string = literal(host)
  if (host === '*') {
    hostPattern = '(?:[\\w-]+(?:\\.[\\w-]+)*|\\[[\\da-f:.]+\\])'
  } else if (host.startsWith('*.')) {
    hostPattern = '(?:[\\w-]+\\.)*' + literal(host.slice(2))
  }
  const port: string = parts[3] ? Number(parts[3]).toString() : '\\d{1,5}'
  return '^' + protocol + '://' + hostPattern + '\\.?:' + port + globPath(parts[4] || '/*') + '$'
}

export function isValidMatch(pattern: string): boolean {
  return compileMatch(pattern).length > 0
}

export function matchesUrl(pattern: string, url: string): boolean {
  const rule: string = compileMatch(pattern)
  const page: RegExpMatchArray | null = url.match(
    /^(https?):\/\/(?:[^\\@/?#\s]*@)?(\[[\da-f:.]+\]|[\w.-]+)(?::(\d{1,5}))?([/?][^#\s]*)?(?:#.*)?$/i)
  if (!rule || !page || Number(page[3]) > 65535) {
    return false
  }
  const protocol: string = page[1].toLowerCase()
  const port: string = page[3] ? Number(page[3]).toString() : (protocol === 'https' ? '443' : '80')
  const path: string = page[4] || ''
  const target: string = protocol + '://' + page[2].toLowerCase() + ':' + port + (path.startsWith('/') ? '' : '/') + path
  return new RegExp(rule).test(target)
}

/** 每项单独传给一个 ArkWeb ScriptItem，单个脚本的语法错误不影响其他注入项。 */
export function injectionCode(script: UserScript): string {
  if (!script.enabled || (script.kind !== 'js' && script.kind !== 'css')) {
    return ''
  }
  const rules: string[] = script.matches.map(compileMatch).filter((rule: string): boolean => rule.length > 0)
  if (!rules.length) {
    return ''
  }
  let body: string = script.source.slice(headerOf(script.source).length)
  if (script.kind === 'css') {
    body = 'if (!document.documentElement) { document.addEventListener("DOMContentLoaded", run, {once: true}); return; }\n' +
      'const style = document.createElement("style");\n' +
      'style.textContent = ' + JSON.stringify(body) + ';\n(document.head || document.documentElement).appendChild(style);'
  }
  const schedule: string = script.runAt === 'document-idle' ?
    'if (!matches()) return;\n' +
    'if (window.requestIdleCallback) window.requestIdleCallback(run, {timeout: 1000}); else setTimeout(run, 0);' :
    'run();'
  // 读取实际目标文档，覆盖链接、跳转和重定向。空闲回调执行前再次核对 SPA 地址。
  return '(() => {\n' +
    'if (window !== window.top) return;\n' +
    'const matches = () => {\n' +
    '  const { protocol, hostname, port, pathname, search } = window.location;\n' +
    '  if (protocol !== "https:" && protocol !== "http:") return false;\n' +
    '  const target = protocol + "//" + hostname + ":" + (port || (protocol === "https:" ? "443" : "80")) + pathname + search;\n' +
    '  return ' + JSON.stringify(rules) + '.some(pattern => new RegExp(pattern).test(target));\n' +
    '};\n' +
    'const run = () => {\n' +
    '  if (!matches()) return;\n' +
    '  (async function() {\n' + body + '\n  })().catch(error => console.warn(' +
    JSON.stringify('[Cygnus] ' + script.name) + ', error));\n' +
    '};\n' + schedule + '\n})();'
}
