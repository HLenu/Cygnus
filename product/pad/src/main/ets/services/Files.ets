// SPDX-License-Identifier: MIT
import { common } from '@kit.AbilityKit'
import { buffer, url, util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit'
import { fileIo, fileUri, picker } from '@kit.CoreFileKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { rcp } from '@kit.RemoteCommunicationKit'

const FILE_LIMIT: number = 32 * 1024 * 1024
const DOWNLOAD_LIMIT: number = 5 * 1024 * 1024

function checkSize(bytes: number): void {
  if (bytes > FILE_LIMIT) {
    throw new Error('文件超过 32 MiB')
  }
}

/**
 * 选择器返回的 URI 通过获授权的文件描述符读取。分块解码时保留跨块的 UTF-8 字符。
 * @throws { Error } 文件超限、无法完整读取或 UTF-8 编码无效。
 */
async function readUtf8(path: string): Promise<string> {
  const file: fileIo.File = await fileIo.open(path, fileIo.OpenMode.READ_ONLY)
  try {
    const size: number = (await fileIo.stat(file.fd)).size
    checkSize(size)
    const block: ArrayBuffer = new ArrayBuffer(Math.min(size, 256 * 1024))
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: true })
    const parts: string[] = []
    let remaining: number = size
    while (remaining > 0) {
      const read: number = await fileIo.read(file.fd, block, { length: Math.min(block.byteLength, remaining) })
      if (read <= 0) {
        throw new Error('读取文件不完整，请重新选择')
      }
      remaining -= read
      parts.push(decoder.decodeToString(new Uint8Array(block, 0, read), { stream: remaining > 0 }))
    }
    return parts.join('').replace(/^\uFEFF/, '')
  } finally {
    await fileIo.close(file)
  }
}

/** @throws { Error } 文件超限、无法完整写入或同步失败。 */
async function writeUtf8(path: string, text: string, local: boolean): Promise<void> {
  const bytes: number = buffer.byteLength(text, 'utf8')
  checkSize(bytes)
  const flags: number = fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
  const file: fileIo.File = await fileIo.open(path, local ? flags | fileIo.OpenMode.CREATE : flags)
  try {
    if (bytes > 0 && await fileIo.write(file.fd, text) !== bytes) {
      throw new Error('文件写入不完整，请检查剩余空间')
    }
    if (local) {
      await fileIo.fsync(file.fd)
    }
  } finally {
    await fileIo.close(file)
  }
}

function subscriptionUrl(address: string, base?: string): string {
  let parsed: url.URL
  try {
    parsed = base ? url.URL.parseURL(address.trim(), base) : url.URL.parseURL(address.trim())
  } catch {
    throw new Error('订阅地址格式有误')
  }
  if (parsed.protocol !== 'https:' || !parsed.hostname || parsed.username || parsed.password) {
    throw new Error('订阅须使用不含账号密码的 HTTPS 地址')
  }
  return parsed.href
}

export class Files {
  private readonly context: common.UIAbilityContext
  private readonly state: string
  private static pending: Promise<void> = Promise.resolve()

  constructor(context: common.UIAbilityContext) {
    this.context = context
    this.state = context.filesDir + '/cygnus.json'
  }

  /** @throws { Error } 文档选择或 UTF-8 读取失败。主动取消则返回 undefined。 */
  async pickText(): Promise<string | undefined> {
    const documents: picker.DocumentViewPicker = new picker.DocumentViewPicker(this.context)
    const paths: string[] = await documents.select({ maxSelectNumber: 1 })
    return paths[0] ? readUtf8(paths[0]) : undefined
  }

  /** @throws { Error } 文档创建或写入失败。主动取消则返回 false。 */
  async saveText(name: string, content: string): Promise<boolean> {
    checkSize(buffer.byteLength(content, 'utf8'))
    const documents: picker.DocumentViewPicker = new picker.DocumentViewPicker(this.context)
    const fileName: string = name.replace(/[\\/:*?"<>|\x00-\x1F]/g, '_')
    const paths: string[] = await documents.save({ newFileNames: [fileName] })
    if (!paths[0]) {
      return false
    }
    await writeUtf8(paths[0], content, false)
    return true
  }

  /** @throws { Error } 现有状态文件读取失败。仅首次运行时允许文件缺失。 */
  async readState(): Promise<string | undefined> {
    await Files.pending
    try {
      return await readUtf8(this.state)
    } catch (error) {
      if ((error as BusinessError).code === 13900002) {
        return undefined
      }
      throw error as Error
    }
  }

  /** @throws { Error } 新状态写入或替换失败，此时仍保留旧状态。 */
  async writeState(json: string): Promise<void> {
    const job: Promise<void> = Files.pending.then(async (): Promise<void> => {
      const temp: string = this.state + '.tmp'
      await writeUtf8(temp, json, true)
      await fileIo.rename(temp, this.state)
    })
    // 调用者收到本次写入的错误，但失败的任务不会阻断后续保存。
    Files.pending = job.catch((): void => {})
    return job
  }

  /** @throws { Error } 相册或沙箱操作失败。主动取消则返回 undefined。 */
  async pickWallpaper(): Promise<string | undefined> {
    const photos: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker()
    const selection: photoAccessHelper.PhotoSelectResult = await photos.select({
      MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
      maxSelectNumber: 1
    })
    if (!selection.photoUris[0]) {
      return undefined
    }
    const root: string = this.context.filesDir + '/'
    const previous: string[] = (await fileIo.listFile(this.context.filesDir))
      .filter((name: string): boolean => /^cygnus-wallpaper-\d+$/.test(name)).sort()
    const image: string = root + 'cygnus-wallpaper-' + Date.now().toString()
    const file: fileIo.File = await fileIo.open(selection.photoUris[0], fileIo.OpenMode.READ_ONLY)
    try {
      const size: number = (await fileIo.stat(file.fd)).size
      checkSize(size)
      if (!size) {
        throw new Error('请选择非空图片')
      }
      await fileIo.copyFile(file.fd, image)
    } finally {
      await fileIo.close(file)
    }
    // 新 URI 避免 Image 显示上一张缓存。保留前一版，直到新设置有机会写入。
    for (let i: number = 0; i < previous.length - 1; i++) {
      await fileIo.unlink(root + previous[i])
    }
    return fileUri.getUriFromPath(image)
  }

  /** @throws { Error } 非 HTTPS、下载失败、超限或返回非规则文本。 */
  async download(address: string): Promise<string> {
    let target: string = subscriptionUrl(address)
    // RCP 在 API 15 即可关闭自动跳转，每跳重新校验协议，并在接收过程中限制大小。
    const session: rcp.Session = rcp.createSession({
      requestConfiguration: {
        transfer: { autoRedirect: false, timeout: { connectMs: 10000, transferMs: 30000 } }
      }
    })
    const bytes: Uint8Array = new Uint8Array(DOWNLOAD_LIMIT)
    let oversized: boolean = false
    try {
      for (let hop: number = 0; hop <= 3; hop++) {
        let size: number = 0
        const response: rcp.Response = await session.get(target, (data: ArrayBuffer): void => {
          if (size + data.byteLength > DOWNLOAD_LIMIT) {
            oversized = true
            session.cancel()
            return
          }
          bytes.set(new Uint8Array(data), size)
          size += data.byteLength
        })
        if (oversized) {
          throw new Error('订阅超过 5 MiB')
        }
        const status: number = response.statusCode
        const location: string | undefined = response.headers.location
        if ([301, 302, 303, 307, 308].includes(status) && location) {
          target = subscriptionUrl(location, target)
          continue
        }
        if (status !== 200) {
          throw new Error('订阅请求失败，HTTP ' + status.toString())
        }
        const format: string = response.headers['content-type'] ?? ''
        const text: string = util.TextDecoder.create('utf-8', { fatal: true })
          .decodeToString(bytes.subarray(0, size)).trim()
        if (!text || /html/i.test(format) || /^</.test(text) || text.includes('\u0000')) {
          throw new Error('请使用非空 UTF-8 规则列表的直链')
        }
        return text
      }
      throw new Error('订阅地址重定向过多')
    } catch (error) {
      if (oversized) {
        throw new Error('订阅超过 5 MiB')
      }
      throw error as Error
    } finally {
      session.close()
    }
  }
}
