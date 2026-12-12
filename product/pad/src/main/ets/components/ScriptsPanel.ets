// SPDX-License-Identifier: MIT
import { checkScript, exportScript, parseScript, Profile, UserScript } from 'browser_core'
import { newId } from '../services/BrowserTab'
import { Files } from '../services/Files'

function timingLabel(value: string): string {
  if (value === 'document-start') return '文档开始'
  if (value === 'document-end') return '文档就绪'
  return '页面空闲'
}

@Component
export struct ScriptsPanel {
  @Link profile: Profile
  @Require files: Files
  @Require save: (next: Profile) => Promise<void>
  @Require notify: (message: string) => void
  @State private busy: boolean = false
  @State private editing: boolean = false
  @State private deleting: string = ''
  @State private kind: string = 'js'
  @State private name: string = ''
  @State private scope: string = ''
  @State private timing: string = 'document-end'
  @State private source: string = ''
  @State private revision: number = 0
  private metadata: UserScript = parseScript('', 'js', '')
  private closed: boolean = false

  aboutToDisappear(): void {
    this.closed = true
  }

  private async perform(action: () => Promise<void>): Promise<void> {
    if (this.busy || this.closed) return
    this.busy = true
    try {
      await action()
    } catch (error) {
      if (this.closed) return
      // 系统开关会先改变外观，写入失败时必须按已保存的值重建。
      this.revision++
      this.notify((error as Error).message || '脚本操作失败，请重试')
    } finally {
      if (!this.closed) this.busy = false
    }
  }

  private edit(item: UserScript): void {
    this.deleting = ''
    this.kind = item.kind
    this.name = item.name
    this.scope = item.matches.join('\n')
    this.timing = item.runAt
    this.source = item.source
    this.metadata = item
    this.editing = true
  }

  private async pick(kind: string): Promise<void> {
    let source: string | undefined
    try {
      source = await this.files.pickText()
    } catch (error) {
      throw new Error('导入失败。' + (error as Error).message)
    }
    if (this.closed || source === undefined) return
    if (source.length > 1024 * 1024 || !source.trim()) {
      throw new Error('请选择有内容且不超过 1 Mi 字符的脚本文件')
    }
    this.edit(parseScript(source, kind, newId()))
  }

  // 粘贴整份脚本时读取已变化的头字段。仅编辑正文时保留上方表单的手动设置。
  private syncHeader(): void {
    if (this.source === this.metadata.source) return
    const parsed: UserScript = parseScript(this.source, this.kind, this.metadata.id)
    if (parsed.name !== this.metadata.name) this.name = parsed.name
    if (parsed.runAt !== this.metadata.runAt) this.timing = parsed.runAt
    if (parsed.matches.join('\n') !== this.metadata.matches.join('\n')) this.scope = parsed.matches.join('\n')
    this.metadata = parsed
  }

  private async commit(): Promise<void> {
    this.syncHeader()
    const previous: UserScript | undefined = this.profile.scripts.find((s: UserScript): boolean => s.id === this.metadata.id)
    const item: UserScript = {
      id: this.metadata.id, name: this.name.trim(), kind: this.kind, runAt: this.timing,
      source: this.source, enabled: previous?.enabled ?? false,
      matches: this.scope.split('\n').map((line: string): string => line.trim())
        .filter((line: string): boolean => line.length > 0)
    }
    checkScript(item)
    if (item.name !== this.metadata.name || item.runAt !== this.metadata.runAt ||
      item.matches.join('\n') !== this.metadata.matches.join('\n')) {
      item.source = exportScript(item)
      checkScript(item)
    }
    const next: Profile = this.profile.copy()
    next.scripts = previous ? next.scripts.map((s: UserScript): UserScript => s.id === item.id ? item : s) :
      next.scripts.concat(item)
    await this.save(next)
    if (this.closed) return
    this.editing = false
    this.notify(previous ? '已保存修改' : '已保存。检查匹配范围后可单独启用')
  }

  private async toggle(item: UserScript, enabled: boolean): Promise<void> {
    if (item.enabled === enabled) return
    const changed: UserScript = {
      id: item.id, kind: item.kind, name: item.name, matches: item.matches,
      runAt: item.runAt, source: item.source, enabled: enabled
    }
    const next: Profile = this.profile.copy()
    next.scripts = next.scripts.map((s: UserScript): UserScript => s.id === item.id ? changed : s)
    await this.save(next)
  }

  private async remove(item: UserScript): Promise<void> {
    const next: Profile = this.profile.copy()
    next.scripts = next.scripts.filter((s: UserScript): boolean => s.id !== item.id)
    await this.save(next)
    if (this.closed) return
    this.deleting = ''
    this.notify('已删除')
  }

  private async download(item: UserScript): Promise<void> {
    const fileName: string = item.name.slice(0, 60) + (item.kind === 'css' ? '.css' : '.user.js')
    let written: boolean = false
    try {
      written = await this.files.saveText(fileName, exportScript(item))
    } catch (error) {
      throw new Error('导出失败。' + (error as Error).message)
    }
    if (written && !this.closed) this.notify('已导出 ' + item.name)
  }

  @Builder
  private creation(kind: string) {
    Row({ space: 8 }) {
      Text(kind === 'js' ? 'JavaScript' : 'CSS 样式')
        .layoutWeight(1).fontSize(15).fontWeight(FontWeight.Medium).fontColor('#18283C')
      Button('新建').height(36).fontSize(14).fontColor(Color.White).backgroundColor('#344F74')
        .accessibilityText('新建 ' + kind.toUpperCase()).onClick(() => this.edit(parseScript('', kind, newId())))
      Button('导入').height(36).fontSize(14).fontColor('#344F74').backgroundColor('#C5E4ECF6')
        .accessibilityText('导入 ' + kind.toUpperCase()).onClick(() => { void this.perform(() => this.pick(kind)) })
    }.width('100%')
  }

  @Builder
  private entry(item: UserScript) {
    Column({ space: 6 }) {
      Divider().color('#C5E4ECF6')
      Row({ space: 8 }) {
        Text(item.kind.toUpperCase()).fontColor('#344F74').fontWeight(FontWeight.Medium).fontSize(12)
          .padding({ left: 7, right: 7, top: 4, bottom: 4 }).backgroundColor('#C5E4ECF6').borderRadius(6)
        Text(item.name).fontColor('#18283C').fontSize(16).fontWeight(FontWeight.Medium)
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Toggle({ type: ToggleType.Switch, isOn: item.enabled }).selectedColor('#344F74')
          .accessibilityText('启用 ' + item.name)
          .onChange((value: boolean) => { void this.perform(() => this.toggle(item, value)) })
      }.width('100%')
      Text(timingLabel(item.runAt) + ' · ' + item.matches.join('、')).width('100%')
        .fontSize(13).fontColor('#526378').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      Row({ space: 6 }) {
        if (this.deleting === item.id) {
          Text('确定删除？').fontSize(14).fontColor('#18283C').layoutWeight(1)
          Button('取消').height(36).fontSize(14).backgroundColor('#C5E4ECF6').fontColor('#344F74')
            .onClick(() => { this.deleting = '' })
          Button('删除').height(36).fontSize(14).backgroundColor('#A43232').fontColor(Color.White)
            .onClick(() => { void this.perform(() => this.remove(item)) })
        } else {
          Button('编辑').height(36).fontSize(14).backgroundColor('#C5E4ECF6').fontColor('#344F74')
            .onClick(() => this.edit(item))
          Button('导出').height(36).fontSize(14).backgroundColor('#C5E4ECF6').fontColor('#344F74')
            .onClick(() => { void this.perform(() => this.download(item)) })
          Blank()
          Button('删除').height(36).fontSize(14).fontColor('#A43232').backgroundColor(Color.Transparent)
            .onClick(() => { this.deleting = item.id })
        }
      }.width('100%')
    }.width('100%')
  }

  @Builder
  private timingOption(value: string) {
    Button(timingLabel(value)).layoutWeight(1).height(36).fontSize(13).padding(3)
      .fontColor(this.timing === value ? Color.White : '#344F74')
      .backgroundColor(this.timing === value ? '#344F74' : '#C5E4ECF6')
      .onClick(() => { this.timing = value })
  }

  @Builder
  private editor() {
    Row({ space: 8 }) {
      Text(this.kind === 'css' ? 'CSS 样式' : 'JavaScript').layoutWeight(1)
        .fontColor('#18283C').fontWeight(FontWeight.Medium).fontSize(16)
      Button('取消').height(36).fontColor('#344F74').fontSize(14).backgroundColor('#C5E4ECF6')
        .onClick(() => { this.editing = false })
      Button('保存').height(36).fontColor(Color.White).fontSize(14).backgroundColor('#344F74')
        .onClick(() => { void this.perform(() => this.commit()) })
    }.width('100%')
    TextInput({ text: this.name, placeholder: '名称' }).height(42).width('100%').fontSize(15)
      .fontColor('#18283C').placeholderColor('#526378').backgroundColor('#A7EAF0F8').borderRadius(12)
      .onChange((value: string) => { this.name = value })
    Text('匹配网址 · 每行一个 @match').fontSize(13).fontColor('#526378')
    TextArea({ text: this.scope, placeholder: 'https://*.example.org/*' })
      .width('100%').height(68).fontSize(14).padding(10).borderRadius(12)
      .fontColor('#18283C').placeholderColor('#526378').backgroundColor('#A7EAF0F8')
      .onChange((value: string) => { this.scope = value })
    Row({ space: 6 }) {
      this.timingOption('document-start')
      this.timingOption('document-end')
      this.timingOption('document-idle')
    }.width('100%')
    Text('源码 · 支持 @name、@match 和 @run-at').fontSize(13).fontColor('#526378')
    TextArea({ text: this.source, placeholder: this.kind === 'css' ? '输入 CSS 样式' : '输入 JavaScript 代码' })
      .width('100%').height(196).fontFamily('monospace').fontSize(14).padding(10).borderRadius(12)
      .fontColor('#18283C').placeholderColor('#526378').backgroundColor('#A7EAF0F8')
      .onChange((value: string) => { this.source = value })
      .onBlur(() => {
        try {
          this.syncHeader()
        } catch {
          // 允许未写完元数据时移动焦点。保存前重新解析并显示具体错误。
        }
      })
  }

  build() {
    Column({ space: 12 }) {
      if (this.editing) {
        this.editor()
      } else {
        this.creation('js')
        this.creation('css')
        Text('新项目默认关闭。脚本能读取匹配网页，请只启用可信代码。切换开关或编辑生效中的项目会重新载入普通网页。无痕标签停用脚本和样式。')
          .fontSize(13).lineHeight(20).fontColor('#526378')
        ForEach(this.profile.scripts, (item: UserScript) => {
          this.entry(item)
        }, (item: UserScript): string => item.id + ':' + item.enabled.toString() + ':' + this.revision.toString())
      }
    }.width('100%').alignItems(HorizontalAlign.Start).enabled(!this.busy)
  }
}
