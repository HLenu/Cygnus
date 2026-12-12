// SPDX-License-Identifier: MIT
import { webview } from '@kit.ArkWeb'
import { BrowserUtils, cloneTab, createTabSession, TabSession } from 'common'
import { FilterEngine, hostOf, injectionCode, PageMedia, Profile, userAgent } from 'browser_core'

let sequence: number = 0

export function newId(): string {
  sequence++
  return Date.now().toString(36) + '-' + sequence.toString(36)
}

export class BrowserRuntime {
  profile: Profile = new Profile()
  filters: FilterEngine = new FilterEngine(this.profile.rules())

  scripts(start: boolean): ScriptItem[] {
    const items: ScriptItem[] = []
    for (const script of this.profile.scripts) {
      if (script.enabled && (script.runAt === 'document-start') === start) {
        const source: string = injectionCode(script)
        if (source) items.push({ script: source, scriptRules: ['*'] })
      }
    }
    return items
  }
}

@Observed
export class BrowserTab {
  session: TabSession
  favicon?: PixelMap = undefined
  forwardAvailable: boolean = false
  blocked: number = 0
  progress: number = 100
  media: PageMedia = new PageMedia()
  controller?: webview.WebviewController
  private agent: string = ''
  private original: string = ''

  constructor(incognito: boolean, url: string = '', title: string = '') {
    this.session = createTabSession({
      id: newId(), isIncognito: incognito, isHome: !url, url: url,
      title: title || hostOf(url) || (incognito ? '无痕主页' : '新标签页')
    })
  }

  attach(controller: webview.WebviewController, profile: Profile): boolean {
    this.controller = controller
    this.original = webview.WebviewController.getDefaultUserAgent()
    this.agent = ''
    return this.applyAgent(this.session.url, profile)
  }

  applyAgent(target: string, profile: Profile): boolean {
    const host: string = hostOf(target)
    if (!host || !this.controller) return true
    const next: string = userAgent(profile.mode(host), this.original)
    if (this.agent !== next) {
      try {
        this.controller.setCustomUserAgent(next)
        this.agent = next
      } catch {
        return false
      }
    }
    return true
  }

  navigate(url: string, profile: Profile): void {
    if (!this.applyAgent(url, profile)) throw new Error('未能切换站点标识')
    if (this.controller) {
      try {
        this.controller.loadUrl(url)
      } catch {
        throw new Error('无法打开该地址，请稍后重试')
      }
    } else {
      this.begin(url)
    }
  }

  canForward(): boolean {
    try {
      return this.controller?.accessForward() ?? false
    } catch {
      return false
    }
  }

  forward(): boolean {
    if (!this.canForward() || !this.controller) return false
    try {
      this.controller.forward()
      return true
    } catch {
      return false
    }
  }

  begin(url: string): void {
    this.blocked = 0
    this.progress = 0
    this.media = new PageMedia()
    this.location(url)
  }

  location(url: string): void {
    if (this.session.url === url || !hostOf(url)) return
    if (hostOf(this.session.url) !== hostOf(url)) this.favicon = undefined
    const next: TabSession = cloneTab(this.session)
    next.url = url
    next.title = hostOf(url)
    next.isHome = false
    this.session = next
  }

  title(value: string): void {
    if (!BrowserUtils.isValidPageTitle(value) || !this.session.url) return
    const next: TabSession = cloneTab(this.session)
    next.title = value.trim().slice(0, 160)
    this.session = next
  }
}
