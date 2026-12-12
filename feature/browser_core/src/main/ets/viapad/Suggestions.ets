// SPDX-License-Identifier: MIT
import type { BookmarkItem, TabSession } from 'common'

export interface Suggestion {
  title: string
  url: string
  tabId: string
}

// 标签优先。不会混合普通/无痕标签，不发出搜索建议请求。
export function suggestions(input: string, active: TabSession, tabs: TabSession[], bookmarks: BookmarkItem[]): Suggestion[] {
  const term: string = input.toLowerCase().trim()
  if (!term) return []
  const results: Suggestion[] = []
  const seen: Set<string> = new Set()
  for (const tab of tabs) {
    if (active.isIncognito !== tab.isIncognito || active.id === tab.id || !tab.url || seen.has(tab.url)) continue
    if (tab.title.toLowerCase().includes(term) || tab.url.toLowerCase().includes(term)) {
      results.push({ title: tab.title, url: tab.url, tabId: tab.id })
      seen.add(tab.url)
      if (results.length === 6) return results
    }
  }
  for (const bookmark of bookmarks) {
    if (seen.has(bookmark.url)) continue
    if (bookmark.title.toLowerCase().includes(term) || bookmark.url.toLowerCase().includes(term)) {
      results.push({ title: bookmark.title, url: bookmark.url, tabId: '' })
      seen.add(bookmark.url)
      if (results.length === 6) return results
    }
  }
  return results
}
