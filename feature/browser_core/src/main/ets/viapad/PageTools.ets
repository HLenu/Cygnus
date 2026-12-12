// SPDX-License-Identifier: MIT
import { hostOf } from './Filters'

export interface MediaLink {
  kind: string
  url: string
}

export function mediaKind(url: string, dest: string): string {
  const path: string = url.split(/[?#]/, 1)[0]
  if (dest === 'audio' || /\.(?:mp3|aac|flac|m4a|ogg|opus|wav)$/i.test(path)) return '音频'
  if (dest === 'video' || /\.(?:mp4|m4v|mov|webm|m3u8|mpd|mkv|ogv)$/i.test(path)) return '视频'
  if (dest === 'image' || /\.(?:png|jpe?g|gif|svg|avif|webp|bmp|ico)$/i.test(path)) return '图片'
  return ''
}

// 仅保留 HTTP(S) 快照，不请求资源，不持久化或记录链接。
export class PageMedia {
  private links: Map<string, string> = new Map()

  add(value: string, dest: string = ''): void {
    if (this.links.size >= 500 || typeof value !== 'string' || value.length > 8192) return
    const kind: string = mediaKind(value, dest)
    if (kind && hostOf(value) && !this.links.has(value)) this.links.set(value, kind)
  }

  snapshot(documentResult: string): MediaLink[] {
    // 不同 ArkWeb 版本会把 JS 字符串原样返回，或再套一层 JSON 字符串。
    const json: string = documentResult.trim().startsWith('"') ? JSON.parse(documentResult) as string : documentResult
    const items: MediaLink[] = JSON.parse(json) as MediaLink[]
    if (Array.isArray(items)) {
      for (const item of items.slice(0, 500)) {
        if (item && typeof item.kind === 'string' && ['audio', 'video', 'image', ''].includes(item.kind)) {
          this.add(item.url, item.kind)
        }
      }
    }
    const results: MediaLink[] = []
    this.links.forEach((kind: string, url: string): void => {
      results.push({ kind: kind, url: url })
    })
    return results.sort((a: MediaLink, b: MediaLink): number =>
      Number(a.kind === '图片') - Number(b.kind === '图片'))
  }
}

export function mediaProbe(): string {
  return '(() => {' +
    'const found = new Map();' +
    'function add(url,kind) {if (url && /^https?:\\/\\//i.test(url) && url.length <= 8192 && ' +
    'found.size < 500 && !found.has(url)) found.set(url, {kind,url});}' +
    'for (const el of document.querySelectorAll("video,audio,source,img")) {' +
    'const owner = el.closest("video,audio"); const kind = owner ? owner.localName : "image";' +
    'add(el.currentSrc,kind); add(el.src,kind); add(el.poster,"image"); if(found.size===500) break;}' +
    'for (const r of performance.getEntriesByType("resource")) {' +
    'add(r.name, r.initiatorType === "img" ? "image" : ' +
    '(["video","audio"].includes(r.initiatorType) ? r.initiatorType : ""));}' +
    'return JSON.stringify(Array.from(found.values()));})()'
}

export function hidingCode(host: string, selectors: string[], index: number = 0): string {
  // 禁止在跨站跳转后插入旧页面样式。一个无效选择器只会影响自身的规则。
  const styles: string = selectors.map((s: string): string => s + '{display:none!important}').join('\n')
  return '(() => {const apply=()=>{if(location.hostname.toLowerCase().replace(/\\.$/,"")!==' + JSON.stringify(host) + ')return;' +
    'const id="__cygnus_filters_' + index.toString() + '";let style=document.getElementById(id);' +
    'if(!style){style=document.createElement("style");style.id=id;' +
    '(document.head||document.documentElement).appendChild(style);}' +
    'style.textContent=' + JSON.stringify(styles) + ';};' +
    'if(document.head||document.documentElement)apply();' +
    'else document.addEventListener("DOMContentLoaded",apply,{once:true});})()'
}

export function hidingBatches(host: string, selectors: string[]): string[] {
  // 长订阅通常含上万条通用选择器。按字符数分片，保持每条选择器完整。
  const result: string[] = []
  let chunk: string[] = []
  let size: number = 0
  for (const selector of selectors) {
    if (size + selector.length + 28 > 16000 && chunk.length) {
      result.push(hidingCode(host, chunk, result.length))
      chunk = []
      size = 0
    }
    chunk.push(selector)
    size += selector.length + 28
  }
  if (chunk.length) result.push(hidingCode(host, chunk, result.length))
  return result
}
