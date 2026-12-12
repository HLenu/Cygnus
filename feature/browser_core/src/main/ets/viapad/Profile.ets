// SPDX-License-Identifier: MIT
import type { BookmarkItem } from 'common'
import { hostOf } from './Filters'
import { isValidMatch } from './UserScripts'
import type { UserScript } from './UserScripts'

export interface FilterList {
  id: string
  name: string
  url: string
  text: string
  enabled: boolean
  updated: number
}

export interface SiteAgent {
  host: string
  agent: string
}

// 旧版自带列表的编辑操作会更新 updated。再校验原文指纹，保留手改过的备份。
function isLegacyDefault(list: FilterList): boolean {
  if (list.id !== 'starter' || list.updated !== 0 || list.url !== '' || list.text.length !== 356) return false
  let hash: number = 0
  for (let i: number = 0; i < list.text.length; i++) {
    hash = (31 * hash + list.text.charCodeAt(i)) | 0
  }
  return hash === 1898366410
}

export function validAgent(value: string): boolean {
  return typeof value === 'string' && /^[\x20-\x7E]{1,512}$/.test(value) && value.trim().length > 0
}

function validHost(host: string): boolean {
  if (host.startsWith('[') && host.endsWith(']')) {
    const raw: string = host.slice(1, -1)
    const segments: string[] = raw.split('::')
    if (segments.length > 2) return false
    let count: number = 0
    for (const segment of segments) {
      if (segment === '') continue
      const blocks: string[] = segment.split(':')
      if (!blocks.every((block: string): boolean => /^[a-f0-9]{1,4}$/.test(block))) return false
      count += blocks.length
    }
    return segments.length === 2 ? count < 8 : count === 8
  }
  if (!host || host.length > 253 || /[^\w.\-\u0080-\uffff]/.test(host)) return false
  const labels: string[] = host.split('.')
  if (/^[0-9.]+$/.test(host)) {
    return labels.length === 4 && labels.every((label: string): boolean =>
      /^(0|[1-9]\d{0,2})$/.test(label) && Number(label) < 256)
  }
  return labels.every((label: string): boolean => label.length > 0 && label.length <= 63)
}

export function validAddress(value: string): boolean {
  if (typeof value !== 'string' || !validHost(hostOf(value)) || /[\s\\\x00-\x1f\x7f]/.test(value)) return false
  const authority: string = value.split(/[/?#]/)[2]
  if (authority.includes('@')) return false
  const port: RegExpMatchArray | null = authority.match(/:(\d*)$/)
  return !port || (port[1] !== '' && Number(port[1]) <= 65535)
}

export function asAddress(input: string): string {
  const value: string = input.trim()
  const candidate: string = /^https?:\/\//i.test(value) ? value : 'https://' + value
  return validAddress(candidate) ? candidate : ''
}

export function navigationTarget(input: string, searchBase: string): string {
  const value: string = input.trim()
  if (value.length === 0) return ''
  if (/^https?:\/\//i.test(value)) return asAddress(value)
  // 本地文件、数据 URI 和外部应用链接不应作为关键词提交给搜索服务。
  if (/^(?:[a-z][\w+.-]*:\/\/|file:|data:|javascript:|about:|mailto:|tel:|blob:)/i.test(value)) return ''
  if (/^(?:[^\s/?#:]+\.[^\s/?#:]+|localhost|\[[\da-f:.]+\]|[\w-]+:\d+)(?:[:/?#]|$)/i.test(value)) {
    const target: string = asAddress(value)
    if (target) return target
  }
  return searchBase + encodeURIComponent(value)
}

// 'desktop' 和 'mobile' 是内置模式，其余字符串是经检查的自定义 UA。
export function userAgent(mode: string, original: string): string {
  if (mode !== 'desktop' && mode !== 'mobile') return mode
  const chrome: RegExpMatchArray | null = original.match(/Chrome\/[\d.]+/)
  const version: string = chrome ? chrome[0] : 'Chrome/131.0.0.0'
  const platform: string = mode === 'desktop' ? 'X11; Linux x86_64' : 'Linux; Android 14; Mobile'
  return 'Mozilla/5.0 (' + platform + ') AppleWebKit/537.36 (KHTML, like Gecko) ' + version +
    (mode === 'desktop' ? ' Safari/537.36' : ' Mobile Safari/537.36')
}

export function checkScript(item: UserScript): void {
  if (!item || typeof item.source !== 'string' || !item.source.trim() || item.source.length > 1024 * 1024 ||
    (item.kind !== 'js' && item.kind !== 'css') || typeof item.enabled !== 'boolean' ||
    typeof item.name !== 'string' || !item.name.trim() || item.name.length > 160 ||
    !['document-start', 'document-end', 'document-idle'].includes(item.runAt)) {
    throw new Error('脚本名称、类型、执行时机或正文无效，单项最多 1 Mi 字符')
  }
  if (!Array.isArray(item.matches) || !item.matches.length || item.matches.length > 256 ||
    !item.matches.every((rule: string): boolean =>
      typeof rule === 'string' && rule.length <= 1024 && isValidMatch(rule))) {
    throw new Error('请检查 @match，例如 https://*.example.org/*')
  }
}

export class Profile {
  static readonly SKY: string = '#EDF3FA'
  version: number = 1
  bookmarks: BookmarkItem[] = []
  scripts: UserScript[] = []
  lists: FilterList[] = []
  allowHosts: string[] = []
  agent: string = 'desktop'
  sites: SiteAgent[] = []
  dark: boolean = false
  background: string = Profile.SKY
  wallpaper: string = ''

  mode(host: string): string {
    const site: SiteAgent | undefined = this.sites.find((item: SiteAgent): boolean => item.host === host)
    return site ? site.agent : this.agent
  }

  rules(): string[] {
    return this.lists.filter((list: FilterList): boolean => list.enabled)
      .map((list: FilterList): string => list.text)
  }

  // 编辑器以不可变方式更新条目。禁用项的编辑不应让用户丢失当前网页和表单。
  injectionChanged(next: Profile): boolean {
    if (this.scripts === next.scripts) return false
    const before: UserScript[] = this.scripts.filter((s: UserScript): boolean => s.enabled)
    const after: UserScript[] = next.scripts.filter((s: UserScript): boolean => s.enabled)
    return before.length !== after.length ||
      before.some((s: UserScript, index: number): boolean => s !== after[index])
  }

  // 每次修改只替换变化的数组。未变的规则列表保留引用，避免无关编辑触发重新编译。
  copy(): Profile {
    const result: Profile = new Profile()
    result.bookmarks = this.bookmarks
    result.scripts = this.scripts
    result.lists = this.lists
    result.allowHosts = this.allowHosts
    result.agent = this.agent
    result.sites = this.sites
    result.dark = this.dark
    result.background = this.background
    result.wallpaper = this.wallpaper
    return result
  }

  backup(): string {
    const data: Profile = this.copy()
    data.wallpaper = ''
    return JSON.stringify(data)
  }
}

function checkId(id: string, used: Set<string>): void {
  if (typeof id !== 'string' || !/^[a-zA-Z0-9_-]{1,80}$/.test(id) || used.has(id)) {
    throw new Error('数据标识缺失或重复')
  }
  used.add(id)
}

function checkHost(host: string, used: Set<string>): void {
  if (typeof host !== 'string' || !validHost(host) || host !== hostOf('https://' + host) || used.has(host)) {
    throw new Error('站点设置无效或重复')
  }
  used.add(host)
}

// 不把外部 JSON 直接当作类实例。全部校验完才可替换本地快照。
export function readProfile(text: string, external: boolean): Profile {
  const data: Profile = JSON.parse(text) as Profile
  if (!data || data.version !== 1 || !Array.isArray(data.bookmarks) || !Array.isArray(data.scripts) ||
    !Array.isArray(data.lists) || !Array.isArray(data.sites) || !Array.isArray(data.allowHosts) ||
    !validAgent(data.agent) || typeof data.dark !== 'boolean' || typeof data.background !== 'string' ||
    !/^#[a-f0-9]{6}$/i.test(data.background) || typeof data.wallpaper !== 'string') {
    throw new Error('文件不是受支持的 Cygnus v1 备份')
  }
  const result: Profile = new Profile()
  const ids: Set<string> = new Set()
  for (const bookmark of data.bookmarks) {
    if (!bookmark || !validAddress(bookmark.url) || typeof bookmark.title !== 'string' ||
      !bookmark.title.trim() || bookmark.isFolder !== false || bookmark.parentId !== '' ||
      !Number.isFinite(bookmark.createdAt) || !Number.isFinite(bookmark.updatedAt)) {
      throw new Error('书签格式或网址无效')
    }
    checkId(bookmark.id, ids)
    result.bookmarks.push({
      id: bookmark.id, title: bookmark.title, url: bookmark.url, iconUrl: '', parentId: '',
      isFolder: false, createdAt: bookmark.createdAt, updatedAt: bookmark.updatedAt, sortOrder: result.bookmarks.length
    })
  }
  ids.clear()
  for (const script of data.scripts) {
    checkScript(script)
    checkId(script.id, ids)
    result.scripts.push({
      id: script.id, name: script.name, matches: script.matches, source: script.source,
      kind: script.kind, runAt: script.runAt, enabled: !external && script.enabled
    })
  }
  ids.clear()
  for (const list of data.lists) {
    if (!list || typeof list.name !== 'string' || !list.name.trim() || typeof list.enabled !== 'boolean' ||
      typeof list.text !== 'string' || !list.text.trim() || !Number.isFinite(list.updated) ||
      typeof list.url !== 'string' || (list.url && (!/^https:\/\//i.test(list.url) || !validAddress(list.url)))) {
      throw new Error('规则列表或订阅地址无效')
    }
    checkId(list.id, ids)
    if (isLegacyDefault(list)) continue
    result.lists.push({
      id: list.id, name: list.name, url: list.url, text: list.text, enabled: list.enabled, updated: list.updated
    })
  }
  ids.clear()
  for (const host of data.allowHosts) checkHost(host, ids)
  ids.clear()
  for (const site of data.sites) {
    if (!site || !validAgent(site.agent)) throw new Error('站点 UA 无效')
    checkHost(site.host, ids)
    result.sites.push({ host: site.host, agent: site.agent })
  }
  result.allowHosts = data.allowHosts
  result.agent = data.agent
  result.dark = data.dark
  result.background = data.background
  result.wallpaper = external ? '' : data.wallpaper
  return result
}
