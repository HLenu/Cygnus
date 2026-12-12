// SPDX-License-Identifier: MIT
import { BookmarkItem } from 'common'
import { Profile } from 'browser_core'
import { BrowserTab } from '../services/BrowserTab'
import { Glass, GlassKind } from './Glass'

@Component
struct TabItem {
  @ObjectLink tab: BrowserTab
  @Prop current: boolean
  @Require select: () => void
  @Require close: () => void

  private tint(): string {
    const colors: string[] = ['#496988', '#607A81', '#837363', '#6D7393', '#53776F', '#826B7B']
    return colors[(this.tab.session.title.charCodeAt(0) || 0) % colors.length]
  }

  build() {
    Row() {
      Row({ space: 9 }) {
        if (this.tab.favicon) {
          Image(this.tab.favicon).width(18).height(18).borderRadius(4).objectFit(ImageFit.Contain)
        } else if (this.tab.session.isIncognito) {
          SymbolGlyph($r('sys.symbol.private_browsing_mode')).fontSize(18).fontColor(['#4D5D7A'])
        } else if (this.tab.session.url) {
          Text(this.tab.session.title.slice(0, 1).toUpperCase()).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor(Color.White).textAlign(TextAlign.Center).width(18).height(18).borderRadius(4)
            .backgroundColor(this.tint())
        } else {
          Image($r('app.media.cygnus')).width(18).height(18).borderRadius(5)
        }
        Text(this.tab.session.title).layoutWeight(1).fontSize(14).fontColor('#192331')
          .fontWeight(this.current ? FontWeight.Medium : FontWeight.Regular)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.height('100%').layoutWeight(1).padding({ left: 12 }).onClick(this.select)
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark')).fontColor(['#6A7788']).fontSize(13)
      }.width(34).height(35).backgroundColor(Color.Transparent)
      .accessibilityText('关闭标签 ' + this.tab.session.title).onClick(this.close)
    }.width('100%').height(41).borderRadius(12)
    .backgroundColor(this.current ? '#CBFFFFFF' : Color.Transparent)
    .border({ width: 0.8, color: this.current ? '#F2FFFFFF' : Color.Transparent })
    .shadow({ radius: this.current ? 8 : 0, color: this.current ? '#23203A55' : Color.Transparent, offsetY: 3 })
  }
}

@Component
export struct TabRail {
  @ObjectLink current: BrowserTab
  @Link tabs: BrowserTab[]
  @Link profile: Profile
  @Link bookmarksOpen: boolean
  @Prop railWidth: number
  @Prop railHeight: number
  @Require select: (tab: BrowserTab) => void
  @Require close: (tab: BrowserTab) => void
  @Require addTab: () => void
  @Require home: () => void
  @Require restore: () => void
  @Require edit: (id: string) => void
  @Require navigate: (url: string) => void
  @Require mode: (incognito: boolean) => void
  @Require menu: () => void
  @Require collapse: () => void
  @Require immerse: () => void

  private others(): BrowserTab[] {
    return this.tabs.filter((tab: BrowserTab): boolean =>
      tab.session.id !== this.current.session.id && tab.session.isIncognito === this.current.session.isIncognito)
  }

  @Builder
  private railAction(symbol: Resource, label: string, id: string, action: () => void) {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 6 }) {
        SymbolGlyph(symbol).fontSize(17).fontColor(['#334B63'])
        Text(label).fontSize(13).fontWeight(FontWeight.Medium).fontColor('#334B63')
      }
    }.height(36).layoutWeight(1).backgroundColor('#56FFFFFF').border({ width: 0.7, color: '#A8FFFFFF' })
    .id(id).accessibilityText(id === 'collapse-rail' ? '收起侧栏' : '沉浸浏览').onClick(action)
  }

  @Builder
  private shortcut(symbol: Resource, label: string, action: () => void) {
    Button({ type: ButtonType.ROUNDED_RECTANGLE }) {
      SymbolGlyph(symbol).fontSize(this.railHeight < 520 ? 21 : 26)
        .fontWeight(FontWeight.Regular).fontColor(['#505D70'])
    }.layoutWeight(1).height(this.railHeight < 520 ? 42 : Math.min(78, this.railWidth * 0.235))
    .borderRadius(this.railHeight < 520 ? 12 : 17)
    .backgroundColor('#74FFFFFF').border({ width: 0.8, color: '#CDFFFFFF', radius: this.railHeight < 520 ? 12 : 17 })
    .shadow({ radius: 9, offsetY: 4, color: '#1F354962' })
    .accessibilityText(label).onClick(action)
  }

  @Builder
  private shortcuts() {
    Column({ space: 10 }) {
      if (this.railHeight < 520) {
        Row({ space: 7 }) {
          this.shortcut($r('sys.symbol.plus'), '新建标签', this.addTab)
          this.shortcut($r('sys.symbol.house'), '回到主页', this.home)
          this.shortcut($r('sys.symbol.bookmark'), '添加或编辑书签', () => this.edit(''))
          this.shortcut($r('sys.symbol.arrow_counterclockwise_clock'), '恢复关闭的标签', this.restore)
        }.width('100%')
      } else {
        Row({ space: 11 }) {
          this.shortcut($r('sys.symbol.plus'), '新建标签', this.addTab)
          this.shortcut($r('sys.symbol.house'), '回到主页', this.home)
        }.width('100%')
        Row({ space: 11 }) {
          this.shortcut($r('sys.symbol.bookmark'), '添加或编辑书签', () => this.edit(''))
          this.shortcut($r('sys.symbol.arrow_counterclockwise_clock'), '恢复关闭的标签', this.restore)
        }.width('100%')
      }
    }.width('100%').padding({ top: 10, left: 15, right: 15, bottom: this.railHeight < 520 ? 4 : 8 })
  }

  @Builder
  private heading(label: string = '') {
    Text(label || (this.current.session.isIncognito ? '当前无痕标签' : '当前标签'))
      .width('100%').fontSize(13).fontColor('#465568').maxLines(1)
      .padding({ top: 14, bottom: 8, left: 12 })
  }

  @Builder
  private segment(label: string, picked: () => boolean, action: () => void) {
    Button(label, { type: ButtonType.ROUNDED_RECTANGLE }).layoutWeight(1).height(34).fontSize(13)
      .fontWeight(picked() ? FontWeight.Medium : FontWeight.Regular).fontColor(picked() ? '#172238' : '#344256')
      .backgroundColor(picked() ? '#C9FFFFFF' : Color.Transparent).borderRadius(11)
      .shadow({ radius: picked() ? 6 : 0, color: picked() ? '#172C3B57' : Color.Transparent, offsetY: 2 })
      .animation({ duration: 170, curve: Curve.EaseOut })
      .onClick(action)
  }

  @Builder
  private bookmark(item: BookmarkItem) {
    Row({ space: 10 }) {
      Text(item.title.slice(0, 1).toUpperCase()).fontColor('#364D69').fontSize(13).fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center).width(25).height(25).borderRadius(7).backgroundColor('#AEFFFFFF')
      Text(item.title).fontColor('#172436').fontSize(14).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
    }.width('100%').height(44).padding({ left: 10, right: 8 })
    .onClick(() => this.navigate(item.url))
    .gesture(LongPressGesture().onAction(() => this.edit(item.id)))
  }

  build() {
    Column() {
      Glass({ kind: GlassKind.Sidebar, radius: 24 })
      Row({ space: 10 }) {
        this.railAction($r('sys.symbol.arrow_left_to_line'), '收起', 'collapse-rail', this.collapse)
        this.railAction($r('sys.symbol.fullscreen'), '沉浸', 'rail-immersive', this.immerse)
      }.width('100%').padding({ top: 12, left: 15, right: 15 })
      if (this.railHeight >= 264) {
        this.shortcuts()
      }
      List({ space: 3 }) {
        if (this.bookmarksOpen) {
          ListItem() {
            this.heading('书签')
          }
          if (this.profile.bookmarks.length === 0) {
            ListItem() {
              Text('还没有书签。点击上方的书签图标添加。').fontSize(13).fontColor('#586677')
                .lineHeight(21).padding(12).width('100%')
            }
          }
          ForEach(this.profile.bookmarks, (item: BookmarkItem) => {
            ListItem() {
              this.bookmark(item)
            }
          }, (item: BookmarkItem): string => item.id + '-' + item.updatedAt.toString())
        } else {
          ListItem() {
            Column() {
              this.heading()
              TabItem({ tab: this.current, current: true,
                select: () => this.select(this.current), close: () => this.close(this.current) })
            }.width('100%')
          }
          if (this.others().length > 0) {
            ListItem() {
              this.heading('其他标签')
            }
          }
          ForEach(this.others(), (tab: BrowserTab) => {
            ListItem() {
              TabItem({ tab: tab, current: false, select: () => this.select(tab), close: () => this.close(tab) })
            }
          }, (tab: BrowserTab): string => tab.session.id)
        }
      }.width('100%').layoutWeight(1).padding({ left: 10, right: 10, bottom: 10 }).scrollBar(BarState.Auto)
      Divider().color('#2220334D')
      Row({ space: 3 }) {
        this.segment('普通', () => !this.bookmarksOpen && !this.current.session.isIncognito, () => this.mode(false))
        this.segment('无痕', () => !this.bookmarksOpen && this.current.session.isIncognito, () => this.mode(true))
        this.segment('书签', () => this.bookmarksOpen, () => { this.bookmarksOpen = !this.bookmarksOpen })
        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.cygnus')).width(27).height(27).borderRadius(14)
        }.width(36).height(36).backgroundColor(Color.Transparent).accessibilityText('Cygnus 菜单').onClick(this.menu)
      }.width('100%').height(58).padding({ left: 10, right: 9 })
    }.width(this.railWidth).height(this.railHeight).borderRadius(24)
    .id('tab-rail')
    .parallelGesture(PanGesture({ direction: PanDirection.Left, distance: 24 })
      .onActionEnd((event: GestureEvent) => {
        if (event.offsetX < -48 && Math.abs(event.offsetX) > Math.abs(event.offsetY) * 1.5) this.collapse()
      }))
    .transition(TransitionEffect.translate({ x: -this.railWidth - 18 })
      .combine(TransitionEffect.opacity(0.35)).animation({ duration: 260, curve: Curve.FastOutSlowIn }))
  }
}
