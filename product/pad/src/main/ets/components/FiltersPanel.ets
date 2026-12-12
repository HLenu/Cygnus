// SPDX-License-Identifier: MIT
import { FilterEngine, FilterList, hostOf, Profile, validAddress } from 'browser_core'
import { Files } from '../services/Files'
import { newId } from '../services/BrowserTab'

@Component
export struct FiltersPanel {
  @Link profile: Profile
  @Prop host: string
  @Prop blocked: number
  @Prop count: number
  @Prop incognito: boolean
  @Require files: Files
  @Require save: (next: Profile) => Promise<void>
  @Require notify: (message: string) => void
  @State private pending: string = ''
  @State private form: string = ''
  @State private name: string = ''
  @State private content: string = ''
  @State private deleting: string = ''
  private editing: string = ''
  private closed: boolean = false

  aboutToDisappear(): void {
    this.closed = true
  }

  private open(form: string, list?: FilterList): void {
    this.deleting = ''
    this.editing = list?.id ?? ''
    this.name = list?.name ?? ''
    this.content = list?.text ?? ''
    this.form = form
  }

  // 网络和选择器返回前不改动原列表。失败时保留旧版本及尚未保存的草稿。
  private async change(label: string, action: () => Promise<void>): Promise<void> {
    if (this.pending || this.closed) return
    this.pending = label
    try {
      await action()
    } catch (error) {
      if (!this.closed) this.notify((error as Error).message || '未能保存，原设置已保留')
    } finally {
      if (!this.closed) this.pending = ''
    }
  }

  private toggleHost(host: string): void {
    void this.change('正在保存白名单', async (): Promise<void> => {
      const next: Profile = this.profile.copy()
      const remove: boolean = next.allowHosts.includes(host)
      if (!remove && (this.incognito || !host)) throw new Error('请在普通网页中添加白名单')
      next.allowHosts = remove ? next.allowHosts.filter((value: string): boolean => value !== host) :
        next.allowHosts.concat(host)
      await this.save(next)
    })
  }

  private async store(text: string, name: string, url: string, id: string): Promise<void> {
    if (this.closed) return
    if (/^\s*[<{]/.test(text) || text.includes('\u0000') || new FilterEngine([text]).count === 0) {
      throw new Error('未识别到有效规则，请检查列表内容')
    }
    const next: Profile = this.profile.copy()
    const previous: FilterList | undefined = next.lists.find((list: FilterList): boolean => list.id === id)
    if (id && !previous) throw new Error('原列表已移除')
    const title: RegExpMatchArray | null = text.match(/^![ \t]*Title:[ \t]*(.+)$/im)
    const item: FilterList = {
      id: id || newId(), name: name.trim() || title?.[1].trim().slice(0, 80) || hostOf(url) || '本地规则',
      text: text, url: url, enabled: previous?.enabled ?? true, updated: Date.now()
    }
    next.lists = previous ? next.lists.map((entry: FilterList): FilterList => entry.id === id ? item : entry) :
      next.lists.concat(item)
    await this.save(next)
    if (!this.closed) {
      this.open('')
      this.notify(previous ? '已更新规则列表' : '已添加并启用规则列表')
    }
  }

  private subscribe(address: string, name: string, id: string = ''): void {
    void this.change('正在下载规则，请保持面板打开', async (): Promise<void> => {
      const url: string = address.trim()
      if (!/^https:\/\//i.test(url) || !validAddress(url)) throw new Error('请输入有效的 HTTPS 列表地址')
      if (this.profile.lists.some((list: FilterList): boolean => list.url === url && list.id !== id)) {
        throw new Error('该地址已订阅，可在列表中更新')
      }
      const text: string = await this.files.download(url)
      await this.store(text, name, url, id)
    })
  }

  private importLocal(): void {
    void this.change('正在导入规则', async (): Promise<void> => {
      const text: string | undefined = await this.files.pickText()
      if (text !== undefined) await this.store(text, '', '', '')
    })
  }

  private modify(item: FilterList, remove: boolean): void {
    void this.change('正在保存规则', async (): Promise<void> => {
      const next: Profile = this.profile.copy()
      const toggled: FilterList = {
        id: item.id, name: item.name, text: item.text, url: item.url, updated: item.updated, enabled: !item.enabled
      }
      next.lists = remove ? next.lists.filter((entry: FilterList): boolean => entry.id !== item.id) :
        next.lists.map((entry: FilterList): FilterList => entry.id === item.id ? toggled : entry)
      await this.save(next)
      if (!this.closed) this.deleting = ''
    })
  }

  @Builder
  private action(label: string, click: () => void, primary: boolean, needsAddress: boolean = false) {
    Button(label).layoutWeight(1).height(36).fontSize(13).padding({ left: 4, right: 4 })
      .backgroundColor(primary ? '#344F74' : '#C5E4ECF6').fontColor(primary ? Color.White : '#344F74')
      .enabled(!needsAddress || this.content.trim().length > 0).onClick(click)
  }

  @Builder
  private overview() {
    Column({ space: 10 }) {
      Row() {
        Text('本页拦截 ' + this.blocked.toString() + ' 次').fontSize(17).fontWeight(FontWeight.Medium)
          .fontColor('#18283C').layoutWeight(1)
        Text(this.count.toString() + ' 条规则生效').fontColor('#344F74').fontSize(13)
      }.width('100%')
      if (this.incognito) {
        Text('无痕页不记录当前站点，请在普通标签页添加白名单。').fontSize(13).fontColor('#526378')
      } else if (this.host) {
        Row({ space: 8 }) {
          Text(this.host).layoutWeight(1).fontSize(14).fontColor('#18283C').maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Button(this.profile.allowHosts.includes(this.host) ? '恢复拦截' : '加入白名单')
            .height(36).fontSize(13).fontColor(Color.White).backgroundColor('#344F74')
            .onClick(() => this.toggleHost(this.host))
        }.width('100%')
      }
    }.alignItems(HorizontalAlign.Start).padding(14).borderRadius(16).backgroundColor('#B3FFFFFF').width('100%')
  }

  @Builder
  private editor() {
    Text(this.form === 'online' ? '订阅规则' : (this.editing ? '编辑规则' : '新建规则'))
      .fontSize(16).fontWeight(FontWeight.Medium).fontColor('#18283C')
    TextInput({ text: this.name, placeholder: '列表名称（可选）' }).height(42).width('100%')
      .backgroundColor('#B8E7EEF6').fontColor('#18283C').placeholderColor('#526378').fontSize(14)
      .onChange((value: string) => { this.name = value })
    if (this.form === 'online') {
      TextInput({ text: this.content, placeholder: '输入或粘贴 HTTPS 规则列表地址' }).height(42).width('100%')
        .backgroundColor('#B8E7EEF6').fontColor('#18283C').placeholderColor('#616C79').fontSize(14)
        .onChange((value: string) => { this.content = value })
      Text('仅在订阅或手动更新时下载，单次上限 5 MiB。更新失败会保留旧版。')
        .fontSize(13).fontColor('#526378')
    } else {
      TextArea({ text: this.content, placeholder: '每行一条，例如\n||ads.example.org^\nexample.org##.banner' })
        .width('100%').height(194).fontSize(14).padding(12).borderRadius(14)
        .backgroundColor('#B8E7EEF6').fontColor('#18283C').placeholderColor('#526378')
        .onChange((value: string) => { this.content = value })
    }
    Row({ space: 8 }) {
      this.action('取消', () => this.open(''), false)
      if (this.form === 'online') {
        this.action('下载并订阅', () => this.subscribe(this.content, this.name), true, true)
      } else {
        this.action('保存规则', () => {
          void this.change('正在保存规则', () => this.store(this.content, this.name, '', this.editing))
        }, true)
      }
    }.width('100%')
  }

  @Builder
  private listRow(list: FilterList) {
    Column({ space: 8 }) {
      Divider().color('#25374A61')
      Text(list.name).fontSize(15).fontWeight(FontWeight.Medium).fontColor('#18283C')
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text((list.url ? hostOf(list.url) : '本地规则') +
        (list.updated ? ' · ' + new Date(list.updated).toLocaleDateString() : ''))
        .fontSize(12).fontColor('#526378').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Row({ space: 8 }) {
        if (this.deleting === list.id) {
          this.action('取消', () => { this.deleting = '' }, false)
          this.action('确认删除', () => this.modify(list, true), true)
        } else {
          this.action(list.enabled ? '已启用' : '已停用', () => this.modify(list, false), list.enabled)
          if (list.url) {
            this.action('更新', () => this.subscribe(list.url, list.name, list.id), false)
          } else {
            this.action('编辑', () => this.open('local', list), false)
          }
          this.action('删除', () => { this.deleting = list.id }, false)
        }
      }.width('100%')
    }.alignItems(HorizontalAlign.Start).width('100%')
  }

  build() {
    Column({ space: 14 }) {
      if (this.pending) {
        Text(this.pending).fontSize(13).fontColor('#344F74')
      }
      if (this.form) {
        this.editor()
      } else {
        this.overview()
        if (this.profile.lists.length === 0) {
          Text('尚未添加规则。你可以自己编写、从本地导入，或手动输入订阅地址。')
            .fontSize(13).fontColor('#526378')
        }
        Row({ space: 8 }) {
          this.action('本地导入', () => this.importLocal(), false)
          this.action('自定义', () => this.open('local'), false)
          this.action('在线订阅', () => this.open('online'), true)
        }.width('100%')
        ForEach(this.profile.lists, (list: FilterList) => {
          this.listRow(list)
        }, (list: FilterList): string => list.id + ':' + list.updated.toString() + ':' + list.enabled.toString())
        if (this.profile.allowHosts.length) {
          Text('白名单').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#18283C')
          ForEach(this.profile.allowHosts, (host: string) => {
            Row({ space: 8 }) {
              Text(host).fontSize(14).fontColor('#18283C').layoutWeight(1)
              Button('移除').height(34).fontSize(13).backgroundColor('#C5E4ECF6').fontColor('#344F74')
                .onClick(() => this.toggleHost(host))
            }.width('100%')
          }, (host: string): string => host)
        }
      }
    }.alignItems(HorizontalAlign.Start).width('100%').enabled(!this.pending)
  }
}
