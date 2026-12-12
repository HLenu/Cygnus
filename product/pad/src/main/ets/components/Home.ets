// SPDX-License-Identifier: MIT
import { BookmarkItem } from 'common'
import { Profile } from 'browser_core'
import { Glass, GlassKind } from './Glass'

@Component
export struct Home {
  @Link profile: Profile
  @Prop compact: boolean
  @Prop barOnTop: boolean
  @Prop incognito: boolean
  @Prop @Watch('resetQuery') tabId: string
  @State query: string = ''
  navigate: (value: string) => void = (): void => {}
  edit: (id: string) => void = (): void => {}
  settings: () => void = (): void => {}
  privacy: () => void = (): void => {}
  keyPress: (event: KeyEvent) => boolean = (): boolean => false

  private resetQuery(): void {
    // 在两个主页间切换时 ArkUI 会复用组件，无痕搜索草稿不能跟着切换。
    this.query = ''
  }

  private needsLightText(): boolean {
    return this.profile.wallpaper.length > 0 || this.incognito
  }

  @Builder
  private bookmark(item: BookmarkItem) {
    Column({ space: 8 }) {
      Text(item.title.slice(0, 1).toUpperCase())
        .fontSize(21).fontWeight(FontWeight.Medium).fontColor('#354F6A')
        .width(52).height(52).borderRadius(17).backgroundColor('#CBFFFFFF').textAlign(TextAlign.Center)
        .border({ width: 0.8, color: '#EFFFFFFF' }).shadow({ radius: 10, color: '#17354A64', offsetY: 4 })
      Text(item.title).fontSize(12).fontColor(this.needsLightText() ? Color.White : '#314963')
        .width('95%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
    }.width(this.compact ? '25%' : '16.66%').height(99)
    .accessibilityText(item.title).onClick(() => this.navigate(item.url))
    .gesture(LongPressGesture().onAction(() => this.edit(item.id)))
  }

  @Builder
  private search() {
    Column() {
      Glass({ kind: GlassKind.Toolbar, radius: 30 })
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(21).fontColor(['#54667E']).margin({ left: 19 })
        TextInput({ text: this.query, placeholder: '搜索或输入网址' })
          .id('home-search').layoutWeight(1).height(48).fontSize(16).padding(4)
          .backgroundColor(Color.Transparent).fontColor('#142136').placeholderColor('#56677D')
          .enterKeyType(EnterKeyType.Search).enableAutoFill(false)
          .onKeyPreIme(this.keyPress)
          .onChange((value: string) => { this.query = value })
          .onSubmit(() => this.navigate(this.query))
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_right')).fontSize(19).fontColor(['#FFFFFF'])
        }.backgroundColor('#263D59').width(40).height(40).margin({ right: 9 })
        .accessibilityText('前往').onClick(() => this.navigate(this.query))
      }.width('100%').height(58)
    }.width('100%').height(58).borderRadius(30)
  }

  build() {
    Scroll() {
      Column() {
        Row({ space: 14 }) {
          Image($r('app.media.cygnus')).width(this.compact ? 50 : 63).height(this.compact ? 50 : 63)
            .borderRadius(this.compact ? 14 : 18).objectFit(ImageFit.Contain)
            .shadow({ radius: 15, color: '#26223855', offsetY: 5 })
          Text(this.incognito ? '无痕浏览' : $r('app.string.app_name'))
            .fontSize(this.compact ? 34 : 44).fontWeight(FontWeight.Medium).letterSpacing(0.6)
            .fontColor(this.needsLightText() ? Color.White : '#17283E')
        }.margin({ bottom: 32 })
        this.search()
        if (this.incognito) {
          Text('无痕标签不加入关闭记录。关闭最后一个无痕标签时尝试清理站点数据。')
            .fontSize(13).fontColor('#DAE3F4').margin({ top: 18 }).textAlign(TextAlign.Center)
        }
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
          ForEach(this.profile.bookmarks, (item: BookmarkItem) => {
            this.bookmark(item)
          }, (item: BookmarkItem): string => item.id + '-' + item.updatedAt.toString())
          Column({ space: 9 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.plus')).fontSize(21).fontColor(['#435873'])
            }.justifyContent(FlexAlign.Center).width(52).height(52).borderRadius(17)
            .backgroundColor('#B9FFFFFF').border({ width: 0.8, color: '#E8FFFFFF' })
            .shadow({ radius: 10, color: '#17354A64', offsetY: 4 })
            Text('添加书签').fontSize(12).fontColor(this.needsLightText() ? Color.White : '#3D516D')
          }.width(this.compact ? '25%' : '16.66%').height(99).id('add-bookmark').onClick(() => this.edit(''))
        }.width('100%').margin({ top: 32 })
        Row({ space: 10 }) {
          Text('搜索由 Bing 提供').fontSize(12).fontColor(this.needsLightText() ? '#EDF2FA' : '#53657D')
          Divider().vertical(true).height(12).color(this.needsLightText() ? '#8DFFFFFF' : '#524C607A')
          Text('隐私与数据').fontSize(12).fontColor(this.needsLightText() ? Color.White : '#334D6D')
            .fontWeight(FontWeight.Medium).height(40).onClick(this.privacy)
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.slider_horizontal_2')).fontSize(18).fontColor(['#415571'])
          }.width(36).height(36).backgroundColor('#ACFFFFFF').accessibilityText('自定义主页').onClick(this.settings)
        }
      }.width('88%').constraintSize({ maxWidth: 580 })
      .padding({ top: this.barOnTop ? 110 : 42, bottom: this.barOnTop ? 42 : 110 })
    }.width('100%').height('100%').scrollBar(BarState.Auto).align(Alignment.Center)
    .backgroundColor(this.needsLightText() || this.profile.background === Profile.SKY ?
      Color.Transparent : this.profile.background)
    .transition(TransitionEffect.asymmetric(
      TransitionEffect.translate({ y: 10 }).combine(TransitionEffect.OPACITY)
        .animation({ duration: 210, curve: Curve.EaseOut }),
      TransitionEffect.IDENTITY))
  }
}
