// Rewritten by HLenu for Cygnus, replacing the OpenHarmony applications_browser tablet stub (da5725e).
// SPDX-License-Identifier: MIT
import { common } from '@kit.AbilityKit'
import { KeyCode } from '@kit.InputKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { BrowserUtils, TabSession } from 'common'
import { webview } from '@kit.ArkWeb'
import { deviceInfo } from '@kit.BasicServicesKit'
import { KeyboardAvoidMode, window } from '@kit.ArkUI'
import { systemShare } from '@kit.ShareKit'
import { uniformTypeDescriptor } from '@kit.ArkData'
import { Suggestion, suggestions } from 'browser_core'
import { FilterEngine, hostOf, IncognitoWebDataCleaner, navigationTarget, Profile, readProfile,
  validAddress } from 'browser_core'
import { BrowserRuntime, BrowserTab } from '../services/BrowserTab'
import { Files } from '../services/Files'
import { Home } from '../components/Home'
import { WebPane } from '../components/WebPane'
import { SidePanel } from '../components/SidePanel'
import { ReadingScroll, Workspace, nextTabIndex } from '../services/Workspace'
import { Glass, GlassKind } from '../components/Glass'
import { TabRail } from '../components/TabRail'

PersistentStorage.persistProp('cygnusSidebarPinned', true)

@Entry
@Component
struct Index {
  @StorageLink('viaExternalUrl') @Watch('openWant') external: string = ''
  @State profile: Profile = new Profile()
  @State current: BrowserTab = new BrowserTab(false)
  @State tabs: BrowserTab[] = []
  @State live: BrowserTab[] = []
  @State version: number = 0
  @State space: Workspace = new Workspace(1080, 760, true)
  @State drawer: boolean = false
  @State bookmarksOpen: boolean = false
  @State barOnTop: boolean = false
  @StorageLink('cygnusSidebarPinned') pinned: boolean = true
  @State immersive: boolean = false
  @State rolled: boolean = false
  private reading: ReadingScroll = new ReadingScroll()
  private windowChange: Promise<void> = Promise.resolve()
  private explained: boolean = false
  private previousModeId: string = ''
  @State landscapeOnly: boolean = false
  @State address: string = ''
  @State matches: Suggestion[] = []
  @State panel: string = ''
  @State ready: boolean = false
  @State rulesCount: number = 0
  @State loadError: string = ''
  @State editing: boolean = false
  private bookmarkId: string = ''
  private closed: TabSession[] = []
  private runtime: BrowserRuntime = new BrowserRuntime()
  private files: Files = new Files(this.getUIContext().getHostContext() as common.UIAbilityContext)
  private input?: TextInputController
  private saving: boolean = false

  aboutToAppear(): void {
    if (canIUse('SystemCapability.ArkUI.ArkUI.Full')) {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
      this.input = new TextInputController()
    }
    this.tabs = [this.current]
    this.resize(this.space.width, this.space.height)
    void this.load()
  }

  aboutToDisappear(): void {
    if (this.immersive) this.setSystemBars(true)
  }

  private async load(): Promise<void> {
    try {
      const source: string | undefined = await this.files.readState()
      if (source !== undefined) {
        this.profile = readProfile(source, false)
        this.runtime.filters = new FilterEngine(this.profile.rules())
      }
      this.runtime.profile = this.profile
      this.rulesCount = this.runtime.filters.count
      this.ready = true
      this.openWant()
    } catch (error) {
      this.loadError = '无法读取 Cygnus 数据。原文件已保留，请检查存储后重试。' + (error as Error).message
    }
  }

  private async save(next: Profile): Promise<void> {
    if (this.saving) throw new Error('正在保存上一次更改')
    this.saving = true
    try {
      const scriptsChanged: boolean = this.profile.injectionChanged(next)
      const rulesChanged: boolean = this.profile.lists !== next.lists
      const agentChanged: boolean = this.profile.agent !== next.agent || this.profile.sites !== next.sites
      const reload: boolean = rulesChanged || this.profile.allowHosts !== next.allowHosts ||
        this.profile.dark !== next.dark || agentChanged
      const filters: FilterEngine = rulesChanged ? new FilterEngine(next.rules()) : this.runtime.filters
      try {
        await this.files.writeState(JSON.stringify(next))
      } catch (error) {
        throw new Error('更改未保存。' + (error as Error).message)
      }
      this.profile = next
      this.runtime.profile = this.profile
      this.runtime.filters = filters
      this.rulesCount = filters.count
      if (scriptsChanged) {
        // 普通 Web 创建时注册 ScriptItem。无痕页未注册脚本，保留其独立会话。
        this.version++
        this.live = this.live.filter((tab: BrowserTab): boolean =>
          tab.session.isIncognito || tab.session.id === this.current.session.id)
      }
      if (agentChanged) {
        for (const tab of this.live) {
          if (!tab.applyAgent(tab.session.url, next)) this.toast('设置已保存，网页标识将在重新打开后生效')
        }
      }
      if (reload && (!scriptsChanged || this.current.session.isIncognito)) this.refresh()
    } finally {
      this.saving = false
    }
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2300 })
    } catch {
      hilog.warn(0, 'Cygnus', 'Window not available for toast')
    }
  }

  private refresh(): void {
    try {
      this.current.controller?.refresh()
    } catch {
      this.toast('网页未就绪，请稍后刷新')
    }
  }

  private openWant(): void {
    if (!this.ready || !this.external) return
    const url: string = this.external
    this.external = ''
    if (!validAddress(url)) return
    if (this.current.session.url || this.current.session.isIncognito) this.add(false, url)
    else this.navigate(url)
  }

  private activate(tab: BrowserTab): void {
    this.showControls()
    this.input?.stopEditing()
    this.drawer = false
    this.bookmarksOpen = false
    this.panel = ''
    this.matches = []
    this.editing = false
    if (tab.session.isIncognito !== this.current.session.isIncognito) {
      this.previousModeId = this.current.session.id
    }
    this.current = tab
    this.address = tab.session.url
    if (tab.session.url) {
      // 保留最近使用的六个 Web 实例。较早的标签只保留 URL、标题与分区。
      this.live = [...this.live.filter((item: BrowserTab): boolean => item.session.id !== tab.session.id), tab].slice(-6)
    }
  }

  private add(incognito: boolean, url: string = '', title: string = ''): void {
    const next: BrowserTab = new BrowserTab(incognito, url, title)
    this.tabs = [...this.tabs, next]
    this.activate(next)
  }

  private closeTab(tab: BrowserTab): void {
    const index: number = this.tabs.findIndex((item: BrowserTab): boolean => item.session.id === tab.session.id)
    if (index < 0) return
    if (!tab.session.isIncognito) {
      this.closed.push(tab.session)
      if (this.closed.length > 25) this.closed.shift()
    }
    this.live = this.live.filter((item: BrowserTab): boolean => item.session.id !== tab.session.id)
    this.tabs = this.tabs.filter((item: BrowserTab): boolean => item.session.id !== tab.session.id)
    if (this.tabs.length === 0) this.add(false)
    else if (tab.session.id === this.current.session.id) {
      const modes: boolean[] = this.tabs.map((item: BrowserTab): boolean => item.session.isIncognito)
      this.activate(this.tabs[nextTabIndex(modes, index, tab.session.isIncognito)])
    }
    if (tab.session.isIncognito && !this.tabs.some((item: BrowserTab): boolean => item.session.isIncognito)) {
      IncognitoWebDataCleaner.getInstance().purgeIncognitoWebData(tab.controller)
    }
  }

  private reopen(): void {
    const item: TabSession | undefined = this.closed.pop()
    if (item) this.add(false, item.url, item.title)
    else this.toast('没有可恢复的普通标签')
  }

  private navigate(value: string): void {
    const url: string = navigationTarget(value, BrowserUtils.getSearchEngineBase('bing'))
    if (!url) {
      this.toast('请输入有效网址或搜索词')
      return
    }
    this.input?.stopEditing()
    this.editing = false
    try {
      this.current.navigate(url, this.profile)
      this.activate(this.current)
      this.address = url
    } catch (error) {
      this.toast((error as Error).message || '无法打开该地址')
    }
  }

  private home(): void {
    this.panel = ''
    this.live = this.live.filter((item: BrowserTab): boolean => item.session.id !== this.current.session.id)
    const index: number = this.tabs.findIndex((item: BrowserTab): boolean => item.session.id === this.current.session.id)
    const fresh: BrowserTab = new BrowserTab(this.current.session.isIncognito)
    this.tabs[index] = fresh
    this.activate(fresh)
  }

  private back(): boolean {
    if (this.immersive) {
      this.showControls()
      return true
    }
    if (this.drawer) {
      this.drawer = false
      return true
    }
    if (this.matches.length || this.editing) {
      this.input?.stopEditing()
      this.matches = []
      return true
    }
    if (this.panel) {
      this.panel = ''
      return true
    }
    try {
      if (this.current.controller?.accessBackward()) {
        this.current.controller.backward()
        return true
      }
    } catch {
      this.toast('暂时无法后退')
      return true
    }
    if (this.current.session.url) this.home()
    else if (this.tabs.length > 1 || this.current.session.isIncognito) this.closeTab(this.current)
    else return false
    return true
  }

  onBackPress(): boolean {
    return this.back()
  }

  private handleShortcut(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down || event.getModifierKeyState?.(['Alt'])) return false
    if (event.keyCode === KeyCode.KEYCODE_F11) {
      if (this.immersive) this.showControls()
      else if (!this.panel) this.enterImmersive()
      return true
    }
    if (event.keyCode === KeyCode.KEYCODE_ESCAPE && (this.immersive || this.rolled || this.drawer)) {
      this.drawer = false
      this.showControls()
      return true
    }
    if (!event.getModifierKeyState?.(['Ctrl'])) return false
    const shift: boolean = event.getModifierKeyState?.(['Shift']) ?? false
    if (shift && event.keyCode !== KeyCode.KEYCODE_T) return false
    switch (event.keyCode) {
      case KeyCode.KEYCODE_B:
        if (!this.panel) this.toggleSidebar()
        break
      case KeyCode.KEYCODE_T:
        if (shift) this.reopen()
        else this.add(this.current.session.isIncognito)
        break
      case KeyCode.KEYCODE_W:
        this.closeTab(this.current)
        break
      case KeyCode.KEYCODE_L:
        this.showControls()
        this.drawer = false
        this.panel = ''
        this.address = this.current.session.url
        try {
          this.getUIContext().getFocusController().requestFocus('address')
          this.input?.setTextSelection(0, this.address.length)
        } catch {
          this.toast('请点按地址栏输入')
        }
        break
      case KeyCode.KEYCODE_R:
        this.refresh()
        break
      default:
        return false
    }
    return true
  }

  private editBookmark(id: string): void {
    this.bookmarkId = id
    this.openPanel('书签')
  }

  private clearOrdinaryData(): void {
    // 旧版 ArkWeb 需要已挂载的控制器来清理资源缓存。
    const normal: BrowserTab | undefined = this.live.find((item: BrowserTab): boolean =>
      !item.session.isIncognito && item.controller !== undefined)
    if (deviceInfo.sdkApiVersion < 18 && !normal?.controller) {
      throw new Error('此系统版本需先打开一个普通网页才能清除缓存')
    }
    try {
      if (deviceInfo.sdkApiVersion >= 18) webview.WebviewController.removeAllCache(true)
      else normal?.controller?.removeCache(true)
      webview.WebCookieManager.clearAllCookiesSync(false)
      webview.WebStorage.deleteAllData(false)
    } catch {
      throw new Error('未能清除全部网页数据，请稍后重试')
    }
    this.closed = []
  }

  private useSuggestion(item: Suggestion): void {
    this.input?.stopEditing()
    this.matches = []
    const tab: BrowserTab | undefined = this.tabs.find((t: BrowserTab): boolean => t.session.id === item.tabId)
    if (tab) this.activate(tab)
    else this.navigate(item.url)
  }

  private resize(width: number, height: number): void {
    if (width <= 0 || height <= 0) return
    if (width >= 840) this.drawer = false
    this.space = new Workspace(width, height, this.pinned, this.immersive)
  }

  private animateLayout(): void {
    this.getUIContext().animateTo({ duration: 260, curve: Curve.FastOutSlowIn }, () => {
      this.resize(this.space.width, this.space.height)
    })
  }

  private setSystemBars(visible: boolean): void {
    const context = this.getUIContext().getHostContext()
    if (!context) return
    // Serialize rapid enter/exit gestures so a late request cannot hide the bars again.
    this.windowChange = this.windowChange.then(async (): Promise<void> => {
      const win: window.Window = await window.getLastWindow(context)
      await win.setWindowLayoutFullScreen(!visible)
      await win.setWindowSystemBarEnable(visible ? ['status', 'navigation'] : [])
      if (canIUse('SystemCapability.Window.SessionManager')) {
        await win.setSpecificSystemBarEnabled('navigationIndicator', visible, true)
      }
    }).catch((): void => {
      hilog.warn(0, 'Cygnus', 'Could not update all system bars for this window')
    })
  }

  private revealBar(): void {
    this.reading.reset()
    this.rolled = false
  }

  private showControls(): void {
    this.revealBar()
    if (!this.immersive) return
    this.immersive = false
    this.animateLayout()
    this.setSystemBars(true)
  }

  private enterImmersive(): void {
    if (this.immersive) return
    this.input?.stopEditing()
    this.matches = []
    this.panel = ''
    this.drawer = false
    this.revealBar()
    this.immersive = true
    this.animateLayout()
    this.setSystemBars(false)
    if (!this.explained) {
      this.explained = true
      this.toast('点击小箭头或按返回键退出沉浸')
    }
  }

  private onReadingScroll(offset: number): void {
    if (this.immersive || this.drawer || this.panel || this.editing) return
    const hidden: boolean = this.reading.hidden(offset, this.rolled)
    if (this.rolled !== hidden) this.rolled = hidden
  }

  private toggleSidebar(): void {
    this.input?.stopEditing()
    this.matches = []
    const fromImmersive: boolean = this.immersive
    this.showControls()
    if (this.space.width < 840) {
      this.drawer = !this.drawer
    } else {
      this.pinned = fromImmersive || !this.pinned
      this.animateLayout()
    }
  }

  private switchMode(incognito: boolean): void {
    this.bookmarksOpen = false
    if (incognito === this.current.session.isIncognito) return
    const candidates: BrowserTab[] = this.tabs.filter((tab: BrowserTab): boolean => tab.session.isIncognito === incognito)
    const last: BrowserTab | undefined = candidates.find((tab: BrowserTab): boolean =>
      tab.session.id === this.previousModeId) ?? candidates[candidates.length - 1]
    if (last) this.activate(last)
    else this.add(incognito)
  }

  private openPanel(section: string): void {
    this.showControls()
    this.input?.stopEditing()
    this.matches = []
    this.drawer = false
    this.panel = section
  }

  private async sharePage(): Promise<void> {
    const url: string = this.current.session.url
    if (!validAddress(url)) return
    if (!canIUse('SystemCapability.Collaboration.SystemShare')) {
      this.toast('此设备不支持系统分享，可在地址栏复制网址')
      return
    }
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: uniformTypeDescriptor.UniformDataType.HYPERLINK, content: url, title: this.current.session.title
      })
      const controller: systemShare.ShareController = new systemShare.ShareController(data)
      await controller.show(this.getUIContext().getHostContext() as common.UIAbilityContext, {})
    } catch {
      this.toast('未能打开系统分享，可在地址栏复制网址')
    }
  }

  private stop(): void {
    try {
      this.current.controller?.stop()
      this.current.progress = 100
    } catch {
      this.toast('暂时无法停止加载')
    }
  }

  @Builder
  private dropdown() {
    Column() {
      Glass({ kind: GlassKind.Sheet, radius: 21 })
      Scroll() {
        Column() {
          ForEach(this.matches, (item: Suggestion) => {
            Row({ space: 10 }) {
              SymbolGlyph(item.tabId ? $r('sys.symbol.rectangle_on_rectangle') : $r('sys.symbol.bookmark'))
                .fontColor(['#4B596B']).fontSize(18)
              Column({ space: 3 }) {
                Text(item.title).fontSize(14).fontColor('#142135').maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(item.url).fontSize(12).fontColor('#5D6D7E').maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Text(item.tabId ? '切换标签' : '打开书签').fontSize(12).fontColor('#3A5F89')
            }.width('100%').height(54).padding({ left: 14, right: 14 }).onClick(() => this.useSuggestion(item))
          }, (item: Suggestion): string => item.tabId + '-' + item.url)
        }.width('100%')
      }.height(Math.min(this.matches.length * 54, Math.max(48, this.space.height - 112))).width('100%')
    }.width(Math.min(this.space.toolbar, 526)).borderRadius(21)
    .height(Math.min(this.matches.length * 54, Math.max(48, this.space.height - 112)) + 12).justifyContent(FlexAlign.Center)
    .transition(TransitionEffect.translate({ y: this.barOnTop ? -8 : 8 })
      .combine(TransitionEffect.OPACITY).animation({ duration: 160, curve: Curve.EaseOut }))
  }

  @Builder
  private tool(icon: Resource, label: string, click: () => void, enabled: () => boolean = (): boolean => true) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(icon).fontSize(this.space.toolbar < 420 ? 18 : 21)
        .fontWeight(FontWeight.Regular).fontColor(['#384354'])
    }.width(this.space.toolbar < 420 ? 34 : 42).height(this.space.toolbar < 420 ? 34 : 42)
    .backgroundColor(Color.Transparent).enabled(enabled()).opacity(enabled() ? 1 : 0.36)
    .accessibilityText(label).onClick(click)
  }

  @Builder
  private protection() {
    Row({ space: 2 }) {
      SymbolGlyph($r('sys.symbol.checkmark_shield')).fontSize(16)
        .fontColor([this.profile.allowHosts.includes(hostOf(this.current.session.url)) ? '#8F6126' : '#485D75'])
      Text(this.profile.allowHosts.includes(hostOf(this.current.session.url)) ? '放行' :
        (this.current.blocked > 999 ? '999+' : this.current.blocked.toString()))
        .fontSize(11).fontColor('#405775').maxLines(1).fontWeight(FontWeight.Medium)
    }.height(38).padding({ left: 10, right: 4 }).id('block-count')
    .accessibilityText('广告拦截，本页已拦截 ' + this.current.blocked.toString() + ' 次')
    .onClick(() => this.openPanel('广告拦截'))
  }

  @Builder
  private omnibox() {
    Row({ space: 1 }) {
      if (this.current.session.url) {
        this.protection()
      } else if (this.space.toolbar >= 360) {
        SymbolGlyph(this.current.session.isIncognito ? $r('sys.symbol.private_browsing_mode') :
          $r('sys.symbol.magnifyingglass')).fontSize(17).fontColor(['#566980']).margin({ left: 11 })
      }
      TextInput({ text: this.address, controller: this.input, placeholder: this.current.session.isIncognito ?
        '无痕浏览' : '搜索或输入网址' })
        .id('address').height(38).layoutWeight(1).fontSize(14).fontColor('#152132').placeholderColor('#576577')
        .padding({ left: 6, right: 6 }).backgroundColor(Color.Transparent).borderRadius(12)
        .textAlign(this.editing || this.space.toolbar < 520 ? TextAlign.Start : TextAlign.Center)
        .selectAll(true).enterKeyType(EnterKeyType.Go).enableAutoFill(false)
        .onFocus(() => {
          this.showControls()
          this.editing = true
        })
        .onBlur(() => {
          this.editing = false
          setTimeout((): void => {
            if (!this.editing) {
              this.matches = []
              this.address = this.current.session.url
            }
          }, 180)
        })
        .onKeyPreIme((event: KeyEvent): boolean => this.handleShortcut(event))
        .onChange((value: string) => {
          this.address = value
          this.matches = suggestions(value, this.current.session,
            this.tabs.map((item: BrowserTab): TabSession => item.session), this.profile.bookmarks)
        })
        .onSubmit(() => this.navigate(this.address))
      if (this.current.session.url) {
        if (this.current.progress < 100) {
          this.tool($r('sys.symbol.xmark'), '停止加载', () => this.stop())
        } else {
          this.tool($r('sys.symbol.arrow_clockwise'), '刷新', () => this.refresh())
        }
      } else if (this.space.toolbar < 520) {
        this.tool($r('sys.symbol.plus'), '新建标签', () => this.add(this.current.session.isIncognito))
      }
    }.height(40).layoutWeight(1).borderRadius(14).margin({ left: 3, right: 3 })
    .backgroundColor(this.current.session.isIncognito ? '#C3DAE2F2' : (this.editing ? '#EBFFFFFF' : '#156A7684'))
    .border({ width: 0.7, color: this.editing ? '#83648CB9' : '#6BFFFFFF' })
    .animation({ duration: 150, curve: Curve.EaseOut })
  }

  @Builder
  private sidebarButton() {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 4 }) {
        SymbolGlyph(this.space.docked ? $r('sys.symbol.arrow_left_to_line') : $r('sys.symbol.arrow_right_to_line'))
          .fontSize(this.space.toolbar < 420 ? 18 : 21).fontColor(['#384354'])
        if (this.space.toolbar >= 560) {
          Text(this.space.docked ? '收起' : '展开').fontSize(13).fontColor('#334B63').fontWeight(FontWeight.Medium)
        }
      }
    }.width(this.space.toolbar >= 560 ? 70 : (this.space.toolbar < 420 ? 34 : 42))
    .height(this.space.toolbar < 420 ? 34 : 40).backgroundColor(Color.Transparent).id('toggle-rail')
    .accessibilityText(this.space.docked ? '收起侧栏' : '展开侧栏').onClick(() => this.toggleSidebar())
  }

  @Builder
  private revealHandle() {
    Button({ type: ButtonType.Capsule }) {
      Row() {
        SymbolGlyph(this.barOnTop ? $r('sys.symbol.chevron_compact_down') : $r('sys.symbol.chevron_compact_up'))
          .fontSize(17).fontWeight(FontWeight.Medium).fontColor(['#405169'])
      }.justifyContent(FlexAlign.Center).width(58).height(20).borderRadius(10).backgroundColor('#D9F5F8FC')
      .border({ width: 0.8, color: '#DFFFFFFF' }).shadow({ radius: 8, offsetY: 2, color: '#42304258' })
    }.width(84).height(44).backgroundColor(Color.Transparent).id('reveal-controls')
    .margin({ top: this.immersive ? 18 : 4, bottom: this.immersive ? 10 : 4 })
    .accessibilityText(this.immersive ? '退出沉浸浏览' : '显示地址栏')
    .onClick(() => this.showControls())
    .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: 12 })
      .onActionEnd((event: GestureEvent) => {
        if (this.barOnTop ? event.offsetY > 16 : event.offsetY < -16) this.showControls()
      }))
    .transition(TransitionEffect.translate({ y: this.barOnTop ? -12 : 12 })
      .combine(TransitionEffect.OPACITY).animation({ duration: 180, curve: Curve.EaseOut }))
  }

  @Builder
  private addressBar() {
    Column() {
      Glass({ kind: GlassKind.Toolbar, radius: 30 })
      Row() {
        this.sidebarButton()
        if (this.space.toolbar >= 295) {
          this.tool($r('sys.symbol.arrow_left'), '后退', () => { this.back() },
            () => !!this.current.session.url || this.tabs.length > 1 || this.current.session.isIncognito)
        }
        if (this.space.toolbar >= 520) {
          this.tool($r('sys.symbol.arrow_right'), '前进', () => {
            if (!this.current.forward()) this.toast('没有可前进的网页')
          }, () => this.current.forwardAvailable)
        }
        this.omnibox()
        if (this.space.toolbar >= 520) {
          this.tool($r('sys.symbol.fullscreen'), '沉浸浏览', () => this.enterImmersive())
        }
        if (this.space.toolbar >= 520) {
          if (this.current.session.url) {
            this.tool($r('sys.symbol.share'), '分享网页', () => { void this.sharePage() })
          } else {
            this.tool($r('sys.symbol.plus'), '新建标签', () => this.add(this.current.session.isIncognito))
          }
        }
        Button({ type: ButtonType.Circle }) {
          Row({ space: 4 }) {
            ForEach([0, 1, 2], (i: number) => {
              Row().width(4).height(4).borderRadius(2).backgroundColor('#384354')
            })
          }
        }.width(this.space.toolbar < 420 ? 34 : 42).height(this.space.toolbar < 420 ? 34 : 42)
        .backgroundColor(Color.Transparent).id('open-menu').accessibilityText('菜单').onClick(() => this.openPanel('main'))
      }.width('100%').height(46).padding({ left: 7, right: 7 })
      if (this.current.progress < 100) {
        Progress({ value: this.current.progress, total: 100, type: ProgressType.Linear })
          .style({ strokeWidth: 2 }).height(2).width('88%').color('#4C78B1').backgroundColor('#19687589')
      }
    }.width(this.space.toolbar).height(58).justifyContent(FlexAlign.Center).borderRadius(30)
    .id('floating-toolbar')
  }

  @Builder
  private rail() {
    TabRail({
      current: this.current, tabs: $tabs, profile: $profile, bookmarksOpen: $bookmarksOpen,
      railWidth: this.space.rail - this.space.inset, railHeight: this.space.height - 2 * this.space.inset,
      select: (tab: BrowserTab) => this.activate(tab), close: (tab: BrowserTab) => this.closeTab(tab),
      addTab: () => this.add(this.current.session.isIncognito), home: () => this.home(),
      restore: () => this.reopen(), edit: (id: string) => this.editBookmark(id),
      navigate: (url: string) => this.navigate(url), mode: (privateMode: boolean) => this.switchMode(privateMode),
      menu: () => this.openPanel('main'), collapse: () => this.toggleSidebar(), immerse: () => this.enterImmersive()
    }).margin({ left: this.space.inset })
  }

  @Builder
  private backdrop() {
    if (this.current.session.isIncognito) {
      Column().width('100%').height('100%').linearGradient({
        angle: 156, colors: [['#495973', 0], ['#18233A', 0.58], ['#0F1625', 1]]
      })
    } else if (this.profile.wallpaper) {
      Image(this.profile.wallpaper).width('100%').height('100%').objectFit(ImageFit.Cover)
      Column().width('100%').height('100%').backgroundColor('#580F1C2D')
    } else {
      Column().width('100%').height('100%').linearGradient({
        angle: 163, colors: [['#A6C5E2', 0], ['#E0EBF5', 0.29], ['#F5F6F7', 0.56],
          ['#D6E2EA', 0.73], ['#F4EBDF', 1]]
      })
      if (this.space.docked && this.current.session.url) {
        // A quiet backdrop behind the rail, independent of the page and its network resources.
        Stack() {
          Column().width('100%').height('100%').linearGradient({
            angle: 184, colors: [['#90B6D7', 0], ['#DAE7F1', 0.23], ['#F7F6F3', 0.46],
              ['#98ABAD', 0.51], ['#A8C3D2', 0.60], ['#DFE7E9', 0.83], ['#B6CBD9', 1]]
          })
          Column().width('100%').height('100%').linearGradient({
            angle: 46, colors: [['#9A8F84', 0], ['#E4D6C3', 0.135], ['#BAAC9F', 0.19],
              ['#D3C9BD', 0.23], ['#00E7DECE', 0.34]]
          })
        }.width(this.space.rail).height('100%')
      }
    }
  }

  @Builder
  private browser() {
    Stack({ alignContent: Alignment.Start }) {
      this.backdrop()
      Row() {
        // Keep the ArkWeb subtree mounted when toggling the rail or resizing a split window.
        Column().width(this.space.docked ? this.space.rail : 0)
        Stack({ alignContent: this.barOnTop ? Alignment.Top : Alignment.Bottom }) {
          ForEach(this.live, (tab: BrowserTab) => {
            WebPane({
              tab: tab, active: tab.session.id === this.current.session.id, dark: this.profile.dark,
              runtime: this.runtime, keyPress: (event: KeyEvent): boolean => this.handleShortcut(event),
              scrollStart: (offset: number) => {
                if (!this.immersive && !this.drawer && !this.panel && !this.editing) this.reading.start(offset)
              },
              scroll: (offset: number) => this.onReadingScroll(offset),
              addressChanged: (item: BrowserTab) => {
                if (this.current.session.id !== item.session.id) return
                if (this.immersive && hostOf(this.address) !== hostOf(item.session.url)) this.showControls()
                else this.revealBar()
                if (!this.editing) this.address = item.session.url
              },
              notify: (message: string) => this.toast(message)
            })
          }, (tab: BrowserTab): string => tab.session.id + '-' +
            (tab.session.isIncognito ? 'private' : this.version.toString()))
          if (!this.current.session.url) {
            Home({ profile: $profile, compact: this.space.page < 580, incognito: this.current.session.isIncognito,
              barOnTop: this.barOnTop, tabId: this.current.session.id, privacy: () => this.openPanel('隐私与数据'),
              navigate: (value: string) => this.navigate(value), edit: (id: string) => this.editBookmark(id),
              settings: () => this.openPanel('自定义主页'), keyPress: (event: KeyEvent): boolean => this.handleShortcut(event) })
          }
          Column({ space: 8 }) {
            if (!this.barOnTop && this.matches.length > 0) {
              this.dropdown()
            }
            this.addressBar()
            if (this.barOnTop && this.matches.length > 0) {
              this.dropdown()
            }
          }.translate({ y: this.immersive || this.rolled ? (this.barOnTop ? -112 : 112) : 0 })
          .opacity(this.immersive || this.rolled ? 0 : 1)
          .animation({ duration: 220, curve: Curve.FastOutSlowIn })
          .width(this.space.toolbar).margin({ top: this.space.inset, bottom: this.space.inset })
          .hitTestBehavior(this.immersive || this.rolled ? HitTestMode.None : HitTestMode.Default)
          .accessibilityLevel(this.immersive || this.rolled ? 'no-hide-descendants' : 'auto')
          if (this.immersive || this.rolled) {
            this.revealHandle()
          }
        }.height('100%').layoutWeight(1).clip(true)
      }.width('100%').height('100%')
      if (this.drawer) {
        Row().width('100%').height('100%').backgroundColor('#42132234').onClick(() => { this.drawer = false })
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut }))
      }
      if (this.space.docked || this.drawer) {
        this.rail()
      }
    }.width('100%').height('100%')
    .onKeyEvent((event: KeyEvent): void => {
      if (this.handleShortcut(event)) event.stopPropagation()
    })
  }

  build() {
    Stack({ alignContent: Alignment.End }) {
      if (this.ready) {
        this.browser()
        if (this.panel) {
          Row().width('100%').height('100%').backgroundColor('#35152236').onClick(() => { this.panel = '' })
            .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut }))
          SidePanel({
            section: $panel, profile: $profile, landscapeOnly: $landscapeOnly,
            tab: this.current, files: this.files, count: this.rulesCount,
            bookmarkId: this.bookmarkId, panelWidth: Math.min(440, this.space.width - 16),
            barOnTop: $barOnTop, share: () => { void this.sharePage() },
            immerse: () => this.enterImmersive(),
            notify: (message: string) => this.toast(message), save: (next: Profile) => this.save(next),
            openTab: (incognito: boolean, url: string) => this.add(incognito, url),
            goHome: () => this.home(), reopen: () => this.reopen(), clearData: () => this.clearOrdinaryData()
          })
        }
      } else {
        Column({ space: 12 }) {
          if (this.loadError) {
            Text(this.loadError).fontColor('#192637')
            Button('重试').onClick(() => { this.loadError = ''; void this.load() })
          } else {
            LoadingProgress().width(32).height(32)
          }
        }.width('100%').padding(28)
      }
    }.width('100%').height('100%').backgroundColor('#EDF3F9')
    .onAreaChange((oldArea: Area, area: Area) => { this.resize(Number(area.width), Number(area.height)) })
  }
}
