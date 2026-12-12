// SPDX-License-Identifier: MIT
// 请求拦截是同步回调。订阅在加载时建立索引，匹配过程中不执行来源不明的正则。
class Address {
  host: string = ''
  tail: string = ''
  url: string
  private lowerUrl?: string

  constructor(url: string) {
    this.url = url
    const authority: RegExpMatchArray | null = url.match(/^https?:\/\/([^/?#\\\s]+)(?=[/?#]|$)/i)
    if (!authority) {
      return
    }
    const server: string = authority[1].slice(authority[1].lastIndexOf('@') + 1)
    const parts: RegExpMatchArray | null = server.match(/^(\[[a-f0-9:.]+\]|[^:\[\]<>]+)(:\d{0,5})?$/i)
    if (parts && (!parts[2] || Number(parts[2].slice(1)) <= 65535)) {
      this.host = parts[1].toLowerCase().replace(/\.$/, '')
      this.tail = (parts[2] ?? '') + url.slice(authority[0].length)
    }
  }

  lower(): string {
    if (this.lowerUrl === undefined) this.lowerUrl = this.url.toLowerCase()
    return this.lowerUrl
  }
}

export function hostOf(url: string): string {
  return new Address(url).host
}

function matchesHost(host: string, domain: string): boolean {
  return host === domain || host.endsWith('.' + domain)
}

// 按常用二级后缀近似判断第一方，IP 地址始终完整比较。
function site(host: string): string {
  if (host.startsWith('[') || /^[\d.]+$/.test(host)) {
    return host
  }
  const labels: string[] = host.split('.')
  const twoLevel: boolean = /\.(?:ac|co|com|edu|gov|net|org)\.[a-z]{2}$/.test(host)
  return labels.slice(twoLevel ? -3 : -2).join('.')
}

class Scope {
  include: string[] = []
  exclude: string[] = []

  static parse(value: string, delimiter: string): Scope | undefined {
    const scope: Scope = new Scope()
    for (const item of value.toLowerCase().split(delimiter)) {
      const part: string = item.trim()
      const negative: boolean = part.startsWith('~')
      const domain: string = negative ? part.slice(1) : part
      if (!/^[a-z0-9_-]+(?:\.[a-z0-9_-]+)*$/.test(domain)) {
        return undefined
      }
      const list: string[] = negative ? scope.exclude : scope.include
      list.push(domain)
    }
    return scope
  }

  accepts(host: string): boolean {
    return !this.exclude.some((domain: string): boolean => matchesHost(host, domain)) &&
      (!this.include.length || this.include.some((domain: string): boolean => matchesHost(host, domain)))
  }
}

// 只回溯至最后一个星号，ABP 的 ^ 消耗一个分隔符或匹配输入结尾。
function matchPattern(text: string, pattern: string, start: boolean, end: boolean): boolean {
  if (!pattern.includes('*') && !pattern.includes('^')) {
    if (start) {
      return end ? text === pattern : text.startsWith(pattern)
    }
    return end ? text.endsWith(pattern) : text.includes(pattern)
  }
  let pos: number = 0
  let p: number = 0
  let retry: number = start ? -1 : 0
  let resume: number = 0
  while (pos < text.length) {
    const ch: string = pattern.charAt(p)
    if (ch === '' && !end) {
      return true
    }
    if (ch === '*') {
      resume = ++p
      retry = pos
    } else if (ch === '^' ? !/[a-z0-9_.%-]/i.test(text.charAt(pos)) : ch === text.charAt(pos)) {
      pos++
      p++
    } else if (retry >= 0) {
      p = resume
      pos = ++retry
    } else {
      return false
    }
  }
  while (pattern.charAt(p) === '*' || pattern.charAt(p) === '^') {
    p++
  }
  return p === pattern.length
}

function requestType(url: string, type: string): string {
  switch (type.toLowerCase()) {
    case 'audio': case 'video': case 'track': return 'media'
    case 'style': return 'stylesheet'
    case 'iframe': case 'frame': return 'subdocument'
    case 'xhr': return 'xmlhttprequest'
    case '': case 'empty': break
    default: return type.toLowerCase()
  }
  const path: string = url.split(/[?#]/, 1)[0]
  if (/\.(?:js|mjs|cjs)$/i.test(path)) return 'script'
  if (/\.(?:gif|png|apng|jpe?g|webp|bmp|avif|svg|ico)$/i.test(path)) return 'image'
  if (/\.css$/i.test(path)) return 'stylesheet'
  if (/\.(?:woff2?|ttf|otf|eot)$/i.test(path)) return 'font'
  if (/\.(?:mp[34]|m4[av]|webm|wav|ogg|m3u8|flac|aac|mpd)$/i.test(path)) return 'media'
  return 'other'
}

const TYPES: string[] = ['script', 'image', 'font', 'media', 'stylesheet', 'xmlhttprequest', 'subdocument',
  'document', 'ping', 'object', 'other']

class NetworkRule {
  exception: boolean = false
  host: string = ''
  pattern: string = ''
  start: boolean = false
  end: boolean = false
  sensitive: boolean = false
  thirdParty?: boolean
  scope?: Scope
  include?: string[]
  exclude?: string[]

  private option(value: string): boolean {
    if (value.startsWith('domain=')) {
      if (this.scope) return false
      this.scope = Scope.parse(value.slice(7), '|')
      return this.scope !== undefined
    }
    if (value === 'match-case') {
      this.sensitive = true
      return true
    }
    const negative: boolean = value.startsWith('~')
    let name: string = negative ? value.slice(1) : value
    if (name === 'third-party' || name === '3p' || name === '1p') {
      this.thirdParty = name === '1p' ? negative : !negative
      return true
    }
    if (name === 'xhr') name = 'xmlhttprequest'
    if (name === 'frame') name = 'subdocument'
    if (name === 'doc') name = 'document'
    const hide: boolean = this.exception && !negative && (name === 'elemhide' || name === 'generichide')
    if (!hide && !TYPES.includes(name)) return false
    if (negative) {
      if (!this.exclude) this.exclude = []
      this.exclude.push(name)
    } else {
      if (!this.include) this.include = []
      this.include.push(name)
    }
    return true
  }

  static parse(line: string): NetworkRule | undefined {
    const rule: NetworkRule = new NetworkRule()
    rule.exception = line.startsWith('@@')
    let pattern: string = rule.exception ? line.slice(2) : line
    const dollar: number = pattern.indexOf('$')
    if (dollar >= 0) {
      for (const value of pattern.slice(dollar + 1).toLowerCase().split(',')) {
        if (!rule.option(value)) return undefined
      }
      pattern = pattern.slice(0, dollar)
    }
    // 跳过不支持的正则和非法锚点，避免把解析失败的限制条件当成通配。
    if (pattern.length > 1024 || /[\s\\]/.test(pattern) ||
      (pattern.startsWith('/') && pattern.endsWith('/') && /[\[\](){}^+?|]|\.\*/.test(pattern))) return undefined
    rule.start = pattern.startsWith('|')
    if (pattern.startsWith('||')) {
      const domain: RegExpMatchArray | null = pattern.slice(2).match(/^([a-z0-9_.*-]+|\[[a-f0-9:.]+\])(?=[\/^:?#|]|$)/i)
      if (!domain) return undefined
      rule.host = domain[1].toLowerCase()
      pattern = pattern.slice(2 + rule.host.length)
    } else if (rule.start) {
      pattern = pattern.slice(1)
    }
    rule.end = pattern.endsWith('|')
    if (rule.end) pattern = pattern.slice(0, -1)
    if (pattern.includes('|') || (!rule.host && !pattern.replace(/[*^]/g, '') && dollar < 0)) return undefined
    rule.pattern = rule.sensitive ? pattern : pattern.toLowerCase()
    return rule
  }

  matches(address: Address, pageHost: string, type: string, pagePolicy: boolean): boolean {
    // 普通 @@ 例外仅针对单次请求，整页放行须显式指定 document。
    if (pagePolicy && !this.include) return false
    if (this.include && !this.include.includes(type)) return false
    if (this.exclude && this.exclude.includes(type)) return false
    if (this.scope && !this.scope.accepts(pageHost)) return false
    if (this.thirdParty !== undefined && (site(address.host) !== site(pageHost)) !== this.thirdParty) return false
    if (this.host.includes('*') && !matchPattern(address.host, this.host, true, true) &&
      !matchPattern(address.host, '*.' + this.host, true, true)) return false
    if (this.host) {
      if (this.pattern === '^' && !this.end) return true
      return matchPattern(this.sensitive ? address.tail : address.tail.toLowerCase(), this.pattern, true, this.end)
    }
    return matchPattern(this.sensitive ? address.url : address.lower(), this.pattern, this.start, this.end)
  }
}

function addToIndex<T>(index: Map<string, T[]>, key: string, rule: T): void {
  const list: T[] | undefined = index.get(key)
  if (list) {
    list.push(rule)
  } else {
    index.set(key, [rule])
  }
}

// 选取模式中必现的四字符片段作索引，如 *tracker* 的 trac 或 /ads/ 的 /ads。
function keyword(pattern: string): string {
  const lower: string = pattern.toLowerCase()
  let best: string = ''
  for (const part of lower.split(/[^a-z0-9_-]+/)) {
    if (part.length > best.length && part !== 'https' && part !== 'http') best = part
  }
  if (best.length >= 4) return best.slice(0, 4)
  for (const literal of lower.split(/[*^]/)) {
    if (literal.length > best.length) best = literal
  }
  if (best.length < 4) return ''
  const offset: number = Math.floor((best.length - 4) / 2)
  return best.slice(offset, offset + 4)
}

class NetworkIndex {
  private domains: Map<string, NetworkRule[]> = new Map()
  private words: Map<string, NetworkRule[]> = new Map()
  private shortRules: NetworkRule[] = []

  add(rule: NetworkRule): void {
    if (rule.host && !rule.host.includes('*')) {
      addToIndex(this.domains, rule.host, rule)
      return
    }
    const key: string = keyword(rule.host + '^' + rule.pattern)
    if (key) addToIndex(this.words, key, rule)
    else this.shortRules.push(rule)
  }

  matches(address: Address, pageHost: string, type: string, pagePolicy: boolean = false): boolean {
    const match: (rule: NetworkRule) => boolean = (rule: NetworkRule): boolean =>
      rule.matches(address, pageHost, type, pagePolicy)
    let suffix: string = address.host
    while (suffix) {
      if (this.domains.get(suffix)?.some(match)) return true
      const dot: number = suffix.indexOf('.')
      if (dot < 0) break
      suffix = suffix.slice(dot + 1)
    }
    if (this.shortRules.some(match)) return true
    if (!this.words.size) return false
    const url: string = address.lower()
    const seen: Set<string> = new Set()
    for (let i: number = 0; i + 4 <= url.length; i++) {
      const key: string = url.slice(i, i + 4)
      const candidates: NetworkRule[] | undefined = this.words.get(key)
      if (candidates && !seen.has(key)) {
        if (candidates.some(match)) return true
        seen.add(key)
      }
    }
    return false
  }
}

class HideRule {
  selector: string
  exception: boolean
  scope?: Scope

  constructor(selector: string, exception: boolean, scope?: Scope) {
    this.selector = selector
    this.exception = exception
    this.scope = scope
  }
}

export class FilterEngine {
  readonly count: number
  private blocks: NetworkIndex = new NetworkIndex()
  private exceptions: NetworkIndex = new NetworkIndex()
  private cosmetic: Map<string, HideRule[]> = new Map()

  constructor(lists: string[]) {
    let count: number = 0
    for (const list of lists) {
      for (const raw of list.split('\n')) {
        const line: string = raw.trim()
        if (!line || line.length > 4096 || /^[!\[<]/.test(line) || /#[@]?[?$%]#/.test(line)) continue
        const delimiter: string = line.includes('#@#') ? '#@#' : '##'
        const pos: number = line.indexOf(delimiter)
        if (pos >= 0) {
          const selector: string = line.slice(pos + delimiter.length).trim()
          if (!selector || /[{};\x00-\x1F]|\/\*|\*\/|^[@+]|:-abp-|:style\(|:xpath\(/i.test(selector)) continue
          const scope: Scope | undefined = pos ? Scope.parse(line.slice(0, pos), ',') : undefined
          if (pos && !scope) continue
          const rule: HideRule = new HideRule(selector, delimiter === '#@#', scope)
          const hosts: string[] = scope && scope.include.length ? scope.include : ['']
          for (const host of hosts) addToIndex(this.cosmetic, host, rule)
        } else {
          if (line.startsWith('#')) continue
          const network: NetworkRule | undefined = NetworkRule.parse(line)
          if (!network) continue
          const index: NetworkIndex = network.exception ? this.exceptions : this.blocks
          index.add(network)
        }
        count++
      }
    }
    this.count = count
  }

  blocked(url: string, pageUrl: string, allowHosts: string[], type: string = ''): boolean {
    const page: Address = new Address(pageUrl)
    if (!page.host || allowHosts.includes(page.host)) return false
    const request: Address = new Address(url)
    if (!request.host) return false
    const kind: string = requestType(request.tail, type)
    return this.blocks.matches(request, page.host, kind) &&
      !this.exceptions.matches(request, page.host, kind) &&
      !this.exceptions.matches(page, page.host, 'document', true)
  }

  selectors(pageUrl: string, allowHosts: string[]): string[] {
    const page: Address = new Address(pageUrl)
    if (!page.host || allowHosts.includes(page.host) || this.exceptions.matches(page, page.host, 'document', true) ||
      this.exceptions.matches(page, page.host, 'elemhide', true)) return []
    const generic: boolean = !this.exceptions.matches(page, page.host, 'generichide', true)
    const hidden: Set<string> = new Set()
    const visible: Set<string> = new Set()
    let suffix: string = page.host
    while (true) {
      const rules: HideRule[] | undefined = this.cosmetic.get(suffix)
      if (rules) {
        for (const rule of rules) {
          if (!generic && !suffix && !rule.exception) continue
          if (rule.scope && !rule.scope.accepts(page.host)) continue
          if (rule.exception) visible.add(rule.selector)
          else hidden.add(rule.selector)
        }
      }
      if (!suffix) break
      const dot: number = suffix.indexOf('.')
      suffix = dot < 0 ? '' : suffix.slice(dot + 1)
    }
    return Array.from(hidden).filter((selector: string): boolean => !visible.has(selector))
  }
}
