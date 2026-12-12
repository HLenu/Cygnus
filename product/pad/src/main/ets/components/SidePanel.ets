// SPDX-License-Identifier: MIT
import { pasteboard } from '@kit.BasicServicesKit'
import { util } from '@kit.ArkTS'
import { window } from '@kit.ArkUI'
import { BookmarkItem, createBookmarkItem } from 'common'
import { asAddress, hostOf, MediaLink, mediaProbe, Profile, readProfile, SiteAgent, validAgent } from 'browser_core'
import { BrowserTab, newId } from '../services/BrowserTab'
import { Files } from '../services/Files'
import { FiltersPanel } from './FiltersPanel'
import { ScriptsPanel } from './ScriptsPanel'
import { Glass, GlassKind } from './Glass'

@Component
export struct SidePanel {
  @Link section: string
  @Link profile: Profile
  @Link landscapeOnly: boolean
  @Link barOnTop: boolean
  @Require immerse: () => void
  @Require share: () => void
  @ObjectLink tab: BrowserTab
  @Prop count: number
  @Prop panelWidth: number
  @Require files: Files
  bookmarkId: string = ''
  @Require notify: (message: string) => void
  @Require save: (next: Profile) => Promise<void>
  @Require openTab: (incognito: boolean, url: string) => void
  @Require goHome: () => void
  @Require reopen: () => void
  @Require clearData: () => void
  @State private clearing: boolean = false
  @State private license: string = ''
  @State private busy: boolean = false
  @State private name: string = ''
  @State private url: string = ''
  @State private editing: string = ''
  @State private deleting: boolean = false
  @State private local: boolean = false
  @State private custom: string = ''
  @State private media: MediaLink[] = []
  @State private pending?: Profile = undefined
  private readonly colors: string[] = [Profile.SKY, '#F3F7F5', '#E6EEF8', '#F7EFE1', '#F1E9F6', '#FFFFFF']
  private scroller: Scroller = new Scroller()

  aboutToAppear(): void {
    if (this.section === '书签') this.editBookmark(this.bookmarkId)
  }

  private host(): string {
    return hostOf(this.tab.session.url)
  }

  private async perform(action: () => Promise<void>): Promise<void> {
    if (this.busy) return
    this.busy = true
    try {
      await action()
    } catch (error) {
      this.notify((error as Error).message || '操作失败，请重试')
    } finally {
      this.busy = false
    }
  }

  private show(name: string): void {
    this.clearing = false
    this.section = name
    this.pending = undefined
    this.scroller.scrollEdge(Edge.Top)
    if (name === '浏览器标识') {
      this.local = !!this.host() && !this.tab.session.isIncognito
      const mode: string = this.selectedAgent()
      this.custom = mode === 'desktop' || mode === 'mobile' ? '' : mode
    } else if (name === '资源嗅探') {
      void this.perform(() => this.sniff())
    }
  }

  private editBookmark(id: string): void {
    const item: BookmarkItem | undefined = this.profile.bookmarks.find((b: BookmarkItem): boolean =>
      id ? b.id === id : b.url === this.tab.session.url)
    this.editing = item?.id ?? ''
    this.name = item ? item.title : (this.tab.session.url ? this.tab.session.title : '')
    this.url = item ? item.url : this.tab.session.url
    this.deleting = false
    this.section = '书签'
  }

  private async storeBookmark(remove: boolean): Promise<void> {
    const next: Profile = this.profile.copy()
    const index: number = next.bookmarks.findIndex((b: BookmarkItem): boolean => b.id === this.editing)
    const items: BookmarkItem[] = next.bookmarks.slice()
    if (remove && index >= 0) {
      items.splice(index, 1)
    } else {
      const url: string = asAddress(this.url)
      if (!url) throw new Error('请输入有效的 HTTP 或 HTTPS 网址')
      const entry: BookmarkItem = createBookmarkItem({
        id: this.editing || newId(), title: this.name.trim() || hostOf(url), url: url,
        createdAt: index >= 0 ? items[index].createdAt : Date.now(),
        sortOrder: index >= 0 ? index : items.length
      })
      if (index >= 0) items[index] = entry
      else items.push(entry)
    }
    next.bookmarks = items
    await this.save(next)
    this.notify(remove ? '已删除书签' : '已保存到主页')
    this.section = ''
  }

  private async moveBookmark(offset: number): Promise<void> {
    const next: Profile = this.profile.copy()
    const items: BookmarkItem[] = next.bookmarks.slice()
    const index: number = items.findIndex((b: BookmarkItem): boolean => b.id === this.editing)
    if (index < 0 || index + offset < 0 || index + offset >= items.length) return
    items.splice(index + offset, 0, items.splice(index, 1)[0])
    next.bookmarks = items
    await this.save(next)
    this.notify('已移至第 ' + (index + offset + 1).toString() + ' 位')
  }

  private selectedAgent(): string {
    return this.local ? this.profile.mode(this.host()) : this.profile.agent
  }

  private agentLabel(): string {
    const value: string = this.selectedAgent()
    if (value === 'desktop') return '平板桌面版'
    if (value === 'mobile') return '手机版'
    return '自定义 UA'
  }

  private async changeAgent(agent: string): Promise<void> {
    const next: Profile = this.profile.copy()
    if (!validAgent(agent) && !(this.local && agent === '')) throw new Error('请输入有效的 UA')
    if (this.local) {
      const host: string = this.host()
      next.sites = next.sites.filter((item: SiteAgent): boolean => item.host !== host)
      if (agent) next.sites.push({ host: host, agent: agent })
    } else {
      next.agent = agent
    }
    await this.save(next)
    this.notify(this.local ? '本站标识已更新' : '默认标识已更新')
  }

  private async sniff(): Promise<void> {
    const web = this.tab.controller
    if (!web) throw new Error('请先打开网页')
    const page = this.tab.media
    let result: string = '[]'
    try {
      result = (await web.runJavaScriptExt(mediaProbe())).getString()
    } catch {
      this.notify('仅显示请求中识别的资源')
    }
    const links: MediaLink[] = page.snapshot(result)
    if (page === this.tab.media) this.media = links
  }

  private async copyLink(url: string): Promise<void> {
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url))
    } catch {
      throw new Error('复制失败，请检查剪贴板是否可用')
    }
    this.notify('已复制资源地址')
  }

  private async importBackup(): Promise<void> {
    let text: string | undefined
    try {
      text = await this.files.pickText()
    } catch (error) {
      throw new Error('无法读取备份。' + (error as Error).message)
    }
    if (text === undefined) return
    const data: Profile = readProfile(text, true)
    data.wallpaper = this.profile.wallpaper
    this.pending = data
  }

  private async restore(): Promise<void> {
    if (!this.pending) return
    await this.save(this.pending)
    this.pending = undefined
    this.notify('备份已恢复，导入的脚本已关闭')
    this.section = ''
  }

  private async showLicense(): Promise<void> {
    const context = this.getUIContext().getHostContext()
    if (!context) throw new Error('当前窗口不可用')
    try {
      const text: Uint8Array = await context.resourceManager.getRawFileContent('LICENSE.txt')
      this.license = util.TextDecoder.create('utf-8').decodeToString(text)
    } catch {
      throw new Error('无法读取应用内的开源许可文件')
    }
    this.show('开源许可')
  }

  private async toggleOrientation(): Promise<void> {
    const context = this.getUIContext().getHostContext()
    if (!context) throw new Error('当前窗口不可用')
    const enable: boolean = !this.landscapeOnly
    try {
      const current: window.Window = await window.getLastWindow(context)
      await current.setPreferredOrientation(enable ? window.Orientation.AUTO_ROTATION_LANDSCAPE :
        window.Orientation.AUTO_ROTATION_RESTRICTED)
      this.landscapeOnly = enable
    } catch {
      throw new Error('无法切换方向，请在全屏窗口重试')
    }
  }

  @Builder
  private hint(text: string) {
    Text(text).fontSize(13).fontColor('#526378').lineHeight(20).width('100%')
  }

  @Builder
  private action(text: string, primary: boolean, task: () => Promise<void>) {
    Button(text).height(41).layoutWeight(1).fontSize(14)
      .fontColor(primary ? '#FFFFFF' : '#344F74').backgroundColor(primary ? '#344F74' : '#C5E4ECF6')
      .onClick(() => { void this.perform(task) })
  }

  @Builder
  private option(icon: Resource, label: string, detail: string, click: () => void) {
    Row({ space: 13 }) {
      SymbolGlyph(icon).fontSize(20).fontColor(['#435573'])
      Text(label).fontSize(16).fontColor('#18283C').layoutWeight(1)
      Text(detail).fontSize(13).fontColor('#526378').maxLines(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor(['#435573']).opacity(0.6)
    }.width('100%').height(49).padding({ left: 10, right: 8 }).onClick(click)
  }

  @Builder
  private mainMenu() {
    Column() {
      Row({ space: 10 }) {
        Button('新建普通标签').layoutWeight(1).height(43).fontSize(14).fontColor('#344F74').backgroundColor('#C5E4ECF6')
          .onClick(() => this.openTab(false, ''))
        Button('新建无痕标签').layoutWeight(1).height(43).fontSize(14).fontColor(Color.White).backgroundColor('#32465E')
          .onClick(() => this.openTab(true, ''))
      }.width('100%').margin({ bottom: 12 })
      this.option($r('sys.symbol.fullscreen'), '沉浸浏览', 'F11', this.immerse)
      if (this.tab.session.url) {
        this.option($r('sys.symbol.house'), '回到主页', '', this.goHome)
        this.option($r('sys.symbol.share'), '分享网页', '', () => {
          this.section = ''
          this.share()
        })
        if (this.tab.canForward()) {
          this.option($r('sys.symbol.chevron_right'), '前进', '', () => {
            if (!this.tab.forward()) this.notify('无法前进')
            this.section = ''
          })
        }
      }
      this.option($r('sys.symbol.arrow_counterclockwise_clock'), '恢复关闭的标签', 'Ctrl+Shift+T', this.reopen)
      this.option($r('sys.symbol.bookmark'), '添加到书签', '', () => this.editBookmark(''))
      this.option($r('sys.symbol.slider_horizontal_2'), '自定义主页', '', () => this.show('自定义主页'))
      this.option($r('sys.symbol.rectangle_split_1x2'), this.barOnTop ? '工具栏移到底部' : '工具栏移到顶部',
        '本次窗口', () => {
          this.getUIContext().animateTo({ duration: 280, curve: Curve.FastOutSlowIn }, () => {
            this.barOnTop = !this.barOnTop
          })
          this.section = ''
        })
      Divider().color('#25374A61').margin({ top: 6, bottom: 6 })
      this.option($r('sys.symbol.checkmark_shield'), '广告拦截', this.tab.blocked.toString() + ' 次', () => this.show('广告拦截'))
      this.option($r('sys.symbol.doc_text'), '脚本与样式', this.profile.scripts.length.toString(),
        () => this.show('脚本与样式'))
      this.option($r('sys.symbol.rectangle_split_2x1'), '浏览器标识', 'UA', () => this.show('浏览器标识'))
      Row({ space: 13 }) {
        SymbolGlyph($r('sys.symbol.moon')).fontSize(21).fontColor(['#435573'])
        Text('网页强制暗色').fontSize(16).fontColor('#18283C').layoutWeight(1)
        Text(this.profile.dark ? '已开' : '已关').fontSize(13).fontColor('#344F74')
      }.width('100%').height(49).padding({ left: 10, right: 12 }).onClick(() => {
        void this.perform(async (): Promise<void> => {
          const next: Profile = this.profile.copy()
          next.dark = !next.dark
          await this.save(next)
        })
      })
      this.option($r('sys.symbol.picture'), '资源嗅探', '', () => this.show('资源嗅探'))
      this.option($r('sys.symbol.folder'), '备份与恢复', 'JSON', () => this.show('备份与恢复'))
      this.option($r('sys.symbol.lock'), '隐私与数据', '', () => this.show('隐私与数据'))
    }.width('100%')
  }

  @Builder
  private bookmarkEditor() {
    TextInput({ text: this.name, placeholder: '名称，留空使用域名' }).id('bookmark-title')
      .fontColor('#18283C').backgroundColor('#B8E7EEF6').maxLength(160)
      .onChange((value: string) => { this.name = value })
    TextInput({ text: this.url, placeholder: 'example.org' }).id('bookmark-url')
      .fontColor('#18283C').backgroundColor('#B8E7EEF6')
      .onChange((value: string) => { this.url = value })
    if (this.tab.session.isIncognito) {
      this.hint('手动保存的书签会出现在普通主页和导出的备份中。')
    }
    Row({ space: 10 }) {
      if (this.editing) {
        if (this.deleting) {
          Button('取消').layoutWeight(1).backgroundColor('#C5E4ECF6').fontColor('#344F74')
            .onClick(() => { this.deleting = false })
          this.action('确认删除', true, () => this.storeBookmark(true))
        } else {
          Button('删除').layoutWeight(1).backgroundColor('#FBEEEB').fontColor('#A53D28')
            .onClick(() => { this.deleting = true })
        }
      }
      if (!this.deleting) {
        this.action('保存书签', true, () => this.storeBookmark(false))
      }
    }.width('100%')
    if (this.editing && this.profile.bookmarks.length > 1) {
      Row({ space: 10 }) {
        this.action('向前移', false, () => this.moveBookmark(-1))
        this.action('向后移', false, () => this.moveBookmark(1))
      }.width('100%')
    }
  }

  @Builder
  private appearance() {
    this.hint('选择默认渐变、纯色或相册壁纸。长按主页书签可以改名、排序或删除。')
    Row() {
      ForEach(this.colors, (color: string) => {
        Button({ type: ButtonType.Circle }) {
          Text(this.profile.background === color && !this.profile.wallpaper ? '✓' : (color === Profile.SKY ? '渐变' : ''))
            .fontSize(12).fontColor('#344F74')
        }.width(36).height(36).backgroundColor(color).border({ color: '#CFD9E5', width: 1 })
        .accessibilityText(color === Profile.SKY ? '默认渐变' : '纯色 ' + color)
        .onClick(() => {
          void this.perform(async (): Promise<void> => {
            const next: Profile = this.profile.copy()
            next.background = color
            next.wallpaper = ''
            await this.save(next)
          })
        })
      }, (color: string): string => color)
    }.width('100%').justifyContent(FlexAlign.SpaceBetween)
    Row() {
      this.action('从相册选择壁纸', true, async (): Promise<void> => {
        const wallpaper: string | undefined = await this.files.pickWallpaper()
        if (!wallpaper) return
        const next: Profile = this.profile.copy()
        next.wallpaper = wallpaper
        await this.save(next)
      })
    }.width('100%')
    Divider().color('#25374A61')
    Row() {
      Text('窗口方向').fontSize(16).fontColor('#18283C').layoutWeight(1)
      Button(this.landscapeOnly ? '跟随系统' : '本次保持横屏')
        .height(38).fontSize(14).fontColor('#344F74').backgroundColor('#C5E4ECF6')
        .onClick(() => { void this.perform(() => this.toggleOrientation()) })
    }.width('100%')
    this.hint('仅作用于本次 Cygnus 窗口。分屏时由系统决定方向。')
  }

  @Builder
  private agentOption(value: string, label: string) {
    Button(label).height(41).layoutWeight(1).fontSize(14)
      .fontColor(this.selectedAgent() === value ? '#FFFFFF' : '#344F74')
      .backgroundColor(this.selectedAgent() === value ? '#344F74' : '#C5E4ECF6')
      .onClick(() => { void this.perform(() => this.changeAgent(value)) })
  }

  @Builder
  private agents() {
    if (this.host() && !this.tab.session.isIncognito) {
      Row({ space: 8 }) {
        Text('只记住本站  ' + this.host()).layoutWeight(1).maxLines(2).fontColor('#18283C').fontSize(14)
        Toggle({ type: ToggleType.Switch, isOn: this.local }).selectedColor('#344F74')
          .onChange((value: boolean) => {
            this.local = value
            const agent: string = this.selectedAgent()
            this.custom = agent === 'desktop' || agent === 'mobile' ? '' : agent
          })
      }.width('100%')
    } else {
      this.hint('当前修改默认标识。无痕浏览不新增站点记忆。')
    }
    Row({ space: 8 }) {
      this.agentOption('desktop', '平板桌面版')
      this.agentOption('mobile', '手机版')
    }.width('100%')
    TextInput({ text: this.custom, placeholder: '自定义 User-Agent' }).maxLength(512)
      .fontColor('#18283C').backgroundColor('#B8E7EEF6').onChange((value: string) => { this.custom = value })
    Row({ space: 8 }) {
      if (this.local) {
        this.action('跟随默认', false, () => this.changeAgent(''))
      }
      this.action('应用自定义', true, async (): Promise<void> => {
        if (!validAgent(this.custom)) throw new Error('自定义 UA 需要 1–512 个可打印 ASCII 字符')
        await this.changeAgent(this.custom.trim())
      })
    }.width('100%')
    Text('当前设置为' + this.agentLabel() + '。站点记忆按完整主机名匹配，优先于默认设置。')
      .fontSize(13).fontColor('#526378').lineHeight(20)
  }

  @Builder
  private resources() {
    Row() {
      this.action('重新提取', false, () => this.sniff())
    }.width('100%')
    Text('已找到 ' + this.media.length.toString() + ' 个 HTTP(S) 链接。部分音视频需要先播放。')
      .fontSize(13).fontColor('#526378').lineHeight(20)
    ForEach(this.media, (item: MediaLink) => {
      Column({ space: 8 }) {
        Text(item.kind).fontColor('#344F74').fontSize(13).fontWeight(FontWeight.Medium)
        Text(item.url).fontColor('#18283C').fontSize(13).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 10 }) {
          this.action('复制链接', false, () => this.copyLink(item.url))
          Button('新标签打开').fontSize(14).backgroundColor('#344F74').layoutWeight(1)
            .onClick(() => this.openTab(this.tab.session.isIncognito, item.url))
        }.width('100%')
        Divider().color('#25374A61')
      }.width('100%').alignItems(HorizontalAlign.Start)
    }, (item: MediaLink): string => item.url)
  }

  @Builder
  private privacy() {
    Text('Cygnus  1.0.0').fontSize(18).fontColor('#18283C').fontWeight(FontWeight.Bold)
    this.hint('Cygnus 免费使用，无广告、无账号、无行为统计。应用只声明联网权限，访问文档和照片时由系统选择器授权。')
    Text('浏览与搜索').fontSize(16).fontColor('#18283C').fontWeight(FontWeight.Medium)
    this.hint('地址建议只在本机匹配书签和同一模式的标签。提交搜索词会访问 Bing。打开网页后，网站和第三方资源可能获取 IP 地址、UA、网址参数及 Cookie。明文 HTTP 可能泄露内容。')
    Text('规则和脚本').fontSize(16).fontColor('#18283C').fontWeight(FontWeight.Medium)
    this.hint('首次安装时规则列表为空，过滤规则由你添加。只有输入地址并确认订阅或手动更新时才请求规则来源。启用的脚本可以读取页面内容、提交数据，样式也能加载外部资源。请只使用可信来源。')
    Text('本机保存的数据').fontSize(16).fontColor('#18283C').fontWeight(FontWeight.Medium)
    this.hint('书签、脚本、规则、站点设置和壁纸副本保存在应用内。可在各管理页删除或通过系统清除应用数据。导出文件不加密，复制的链接会写入剪贴板，请自行保管。')
    this.hint('无痕使用独立站点存储，关闭最后一个无痕标签时尝试清理，且不运行用户脚本和样式。网站仍能识别访问。手动保存的书签、设置和导出文件仍保留。')
    Divider().color('#25374A61')
    if (this.clearing) {
      this.hint('将清除普通网页的 Cookie、站点存储、资源缓存和最近关闭记录。网站可能需要重新登录。打开中的网页仍可产生数据。')
      Row({ space: 8 }) {
        Button('取消').layoutWeight(1).backgroundColor('#C5E4ECF6').fontColor('#344F74')
          .onClick(() => { this.clearing = false })
        Button('确认清除').layoutWeight(1).backgroundColor('#A4352D').fontColor(Color.White)
          .onClick(() => {
            try {
              this.clearData()
              this.clearing = false
              this.notify('已清除普通网页数据')
            } catch (error) {
              this.notify((error as Error).message || '未能清除全部网页数据')
            }
          })
      }.width('100%')
    } else {
      Button('清除普通网页数据').width('100%').backgroundColor('#FBEDEA').fontColor('#A4352D')
        .onClick(() => { this.clearing = true })
    }
    this.hint('基于 OpenHarmony applications_browser 开源改造，Cygnus 重构了平板界面并增加过滤、脚本和本地数据管理。')
    Button('查看开源许可与图标授权').width('100%').backgroundColor('#C5E4ECF6').fontColor('#344F74')
      .onClick(() => { void this.perform(() => this.showLicense()) })
  }

  @Builder
  private backup() {
    this.hint('备份包含书签、用户脚本、规则全文、订阅地址、白名单、UA 和显示设置。请妥善保管，壁纸图片不随备份迁移。')
    if (this.pending) {
      Text('即将替换本地数据').fontWeight(FontWeight.Medium).fontColor('#A53D28')
      this.hint(this.pending.bookmarks.length + ' 个书签，' + this.pending.scripts.length + ' 份脚本或样式，' +
        this.pending.lists.length + ' 份规则。恢复后脚本全部关闭，需手动启用。')
      Row({ space: 8 }) {
        Button('取消').layoutWeight(1).backgroundColor('#C5E4ECF6').fontColor('#344F74')
          .onClick(() => { this.pending = undefined })
        this.action('确认恢复', true, () => this.restore())
      }.width('100%')
    } else {
      Row({ space: 8 }) {
        this.action('导入 JSON', false, () => this.importBackup())
        this.action('导出 JSON', true, async (): Promise<void> => {
          if (await this.files.saveText('Cygnus-backup.json', this.profile.backup())) this.notify('备份已保存')
        })
      }.width('100%')
    }
  }

  build() {
    Column() {
      Glass({ kind: GlassKind.Sheet, radius: 25 })
      Row({ space: 8 }) {
        if (this.section !== 'main') {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(20).fontColor(['#435573'])
          }.width(36).height(36).backgroundColor('#C7E2EBF4').accessibilityText('返回')
          .onClick(() => this.show(this.section === '开源许可' ? '隐私与数据' : 'main'))
        } else {
          Image($r('app.media.cygnus')).width(33).height(33).borderRadius(8)
        }
        Text(this.section === 'main' ? $r('app.string.app_name') : this.section).fontSize(21).fontWeight(FontWeight.Bold).fontColor('#18283C').layoutWeight(1)
        if (this.busy) {
          LoadingProgress().width(20).height(20)
        }
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(19).fontColor(['#435573'])
        }.width(36).height(36).backgroundColor('#C7E2EBF4').accessibilityText('关闭面板')
        .onClick(() => { this.section = '' })
      }.height(68).width('100%').padding({ left: 20, right: 20 })
      Scroll(this.scroller) {
        Column({ space: 16 }) {
          if (this.section === 'main') {
            this.mainMenu()
          } else if (this.section === '广告拦截') {
            FiltersPanel({ profile: $profile, files: this.files, save: this.save, notify: this.notify,
              host: this.host(), blocked: this.tab.blocked, count: this.count, incognito: this.tab.session.isIncognito })
          } else if (this.section === '脚本与样式') {
            ScriptsPanel({ profile: $profile, files: this.files, save: this.save, notify: this.notify })
          } else if (this.section === '书签') {
            this.bookmarkEditor()
          } else if (this.section === '自定义主页') {
            this.appearance()
          } else if (this.section === '浏览器标识') {
            this.agents()
          } else if (this.section === '资源嗅探') {
            this.resources()
          } else if (this.section === '隐私与数据') {
            this.privacy()
          } else if (this.section === '开源许可') {
            Text(this.license).width('100%').fontSize(13).lineHeight(20).fontColor('#314761')
          } else {
            this.backup()
          }
        }.width('100%').padding({ left: 20, right: 20, top: 8, bottom: 28 }).alignItems(HorizontalAlign.Start)
        .enabled(!this.busy)
      }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
    }.width(this.panelWidth).height('96%').borderRadius(25).margin({ right: 8 }).id('settings-sheet')
    .transition(TransitionEffect.translate({ x: this.panelWidth + 12 })
      .combine(TransitionEffect.opacity(0.4)).animation({ duration: 240, curve: Curve.FastOutSlowIn }))
  }
}
