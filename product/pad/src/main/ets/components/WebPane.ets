// SPDX-License-Identifier: MIT
import { webview } from '@kit.ArkWeb'
import { deviceInfo } from '@kit.BasicServicesKit'
import { hidingBatches, hostOf } from 'browser_core'
import { BrowserRuntime, BrowserTab } from '../services/BrowserTab'

class PrivateFormPolicy implements AttributeModifier<WebAttribute> {
  applyNormalAttribute(component: WebAttribute): void {
    if (deviceInfo.sdkApiVersion >= 23) component.enableAutoFill(false)
  }
}

function destination(request: WebResourceRequest): string {
  for (const header of request.getRequestHeader()) {
    if (header.headerKey.toLowerCase() === 'sec-fetch-dest') return header.headerValue.toLowerCase()
  }
  return ''
}

function emptyResponse(): WebResourceResponse {
  const response: WebResourceResponse = new WebResourceResponse()
  response.setResponseCode(204)
  response.setReasonMessage('No Content')
  response.setResponseMimeType('text/plain')
  response.setResponseEncoding('utf-8')
  response.setResponseData('')
  response.setResponseHeader([{ headerKey: 'Cache-Control', headerValue: 'no-store' }])
  response.setResponseIsReady(true)
  return response
}

@Component
export struct WebPane {
  @ObjectLink tab: BrowserTab
  @Prop @Watch('visibilityChanged') active: boolean
  @Prop dark: boolean
  @Require runtime: BrowserRuntime
  keyPress: (event: KeyEvent) => boolean = (): boolean => false
  addressChanged: (tab: BrowserTab) => void = (): void => {}
  @Require scrollStart: (offset: number) => void
  @Require scroll: (offset: number) => void
  private scrollY: number = 0
  @Require notify: (message: string) => void
  private web: webview.WebviewController = new webview.WebviewController()
  private entry: string = ''
  private starts: ScriptItem[] = []
  private ends: ScriptItem[] = []
  private ready: boolean = false
  private page: number = 0
  private styled: number = -1
  private prepared: boolean = false
  private policy?: PrivateFormPolicy

  aboutToAppear(): void {
    this.entry = this.tab.session.url
    if (this.tab.session.isIncognito) {
      this.policy = new PrivateFormPolicy()
    } else {
      this.starts = this.runtime.scripts(true)
      this.ends = this.runtime.scripts(false)
    }
  }

  aboutToDisappear(): void {
    this.ready = false
    if (this.tab.controller === this.web) {
      this.tab.controller = undefined
      this.tab.forwardAvailable = false
    }
  }

  private visibilityChanged(): void {
    if (!this.ready) return
    try {
      if (this.active) this.web.onActive()
      else this.web.onInactive()
    } catch {
      if (this.active) this.notify('网页未就绪，请稍后刷新')
    }
  }

  private beginDocument(url: string): void {
    this.page++
    this.tab.begin(url)
  }

  private intercept(request: WebResourceRequest): WebResourceResponse | null {
    if (!this.ready) return null
    const url: string = request.getRequestUrl()
    if (request.isMainFrame()) {
      if (hostOf(url)) {
        // 主请求可能先于导航提交、onPageBegin 和子资源回调。一个文档只分配一次序号。
        this.beginDocument(url)
        this.prepared = true
      }
      return null
    }
    const kind: string = destination(request)
    if (this.runtime.filters.blocked(url, this.tab.session.url, this.runtime.profile.allowHosts, kind)) {
      this.tab.blocked++
      return emptyResponse()
    }
    this.tab.media.add(url, kind)
    return null
  }

  private async hideElements(): Promise<void> {
    if (this.styled === this.page || !this.ready) return
    const page: number = this.page
    const url: string = this.tab.session.url
    const selectors: string[] = this.runtime.filters.selectors(url, this.runtime.profile.allowHosts)
    this.styled = page
    if (!selectors.length) return
    try {
      const batches: string[] = hidingBatches(hostOf(url), selectors)
      for (const code of batches) {
        if (!this.ready || this.page !== page) return
        await this.web.runJavaScript(code)
      }
    } catch {
      // Web 正在切换文档时执行可能失败，onPageEnd 再试。
      if (this.page === page) this.styled = -1
    }
  }

  build() {
    // Draw into the same scene as the floating controls so the material can sample the page underneath.
    Web({ src: this.entry, controller: this.web, incognitoMode: this.tab.session.isIncognito,
      renderMode: RenderMode.SYNC_RENDER })
      .width('100%').height('100%')
      .attributeModifier(this.policy)
      .cacheMode(this.tab.session.isIncognito ? CacheMode.Online : CacheMode.Default)
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .fileAccess(false)
      .geolocationAccess(false)
      .metaViewport(true)
      .overviewModeAccess(true)
      .zoomAccess(true)
      .darkMode(this.dark ? WebDarkMode.On : WebDarkMode.Off)
      .forceDarkAccess(this.dark)
      .runJavaScriptOnDocumentStart(this.starts)
      .runJavaScriptOnDocumentEnd(this.ends)
      .onControllerAttached(() => {
        this.ready = true
        if (!this.tab.attach(this.web, this.runtime.profile) && this.active) this.notify('未能应用浏览器标识')
        if (!this.active) this.visibilityChanged()
      })
      .onInterceptKeyEvent((event: KeyEvent): boolean => this.active && this.keyPress(event))
      .onTouch((event: TouchEvent) => {
        if (this.active && event.type === TouchType.Down) this.scrollStart(this.scrollY)
      })
      .onScroll((event: OnScrollEvent) => {
        this.scrollY = event.yOffset
        if (this.active) this.scroll(this.scrollY)
      })
      .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
        if (!event.data.isMainFrame()) return false
        const target: string = event.data.getRequestUrl()
        if (!hostOf(target)) return target !== 'about:blank'
        if (this.ready && !this.tab.applyAgent(target, this.runtime.profile) && this.active) {
          this.notify('未能切换站点标识')
        }
        return false
      })
      .onInterceptRequest((event: OnInterceptRequestEvent) => this.intercept(event.request))
      .onPageBegin((event: OnPageBeginEvent) => {
        if (!this.ready || !hostOf(event.url)) return
        // ArkWeb 可在 onPageBegin 之前启动预加载。不能抹掉已记录的子资源和拦截次数。
        if (!this.prepared) this.beginDocument(event.url)
        else this.tab.location(event.url)
        this.prepared = false
        this.addressChanged(this.tab)
      })
      .onNavigationEntryCommitted((details: LoadCommittedDetails) => {
        if (!this.ready || !details.isMainFrame || !hostOf(details.url)) return
        this.tab.location(details.url)
        this.tab.forwardAvailable = this.tab.canForward()
        this.addressChanged(this.tab)
      })
      .onPageVisible((event: OnPageVisibleEvent) => {
        // 冷启动时导航提交回调可能仍指向空白文档。新文档开始显示后再注入。
        if (this.ready && hostOf(event.url) === hostOf(this.tab.session.url)) void this.hideElements()
      })
      .onTitleReceive((event) => {
        if (this.ready && event) this.tab.title(event.title)
      })
      .onFaviconReceived((event: OnFaviconReceivedEvent) => {
        if (this.ready) this.tab.favicon = event.favicon
      })
      .onProgressChange((event) => {
        if (this.ready && event) this.tab.progress = event.newProgress
      })
      .onPageEnd((event: OnPageEndEvent) => {
        if (!this.ready || !hostOf(event.url)) return
        this.prepared = false
        this.tab.progress = 100
        this.tab.forwardAvailable = this.tab.canForward()
        void this.hideElements()
      })
      .onErrorReceive((event) => {
        if (this.ready && event && event.request.isMainFrame()) {
          this.tab.progress = 100
          if (this.active && event.error.getErrorCode() !== -3) {
            this.notify('网页载入失败，可刷新重试')
          }
        }
      })
      // Never keep the previous page on screen during a mode switch.
      .opacity(this.active ? 1 : 0)
      .animation({ duration: this.active ? 150 : 0, curve: Curve.EaseOut })
      .visibility(this.active ? Visibility.Visible : Visibility.None)
  }
}
