# Cygnus

**Cygnus 1.0.0** 是面向 Huawei MatePad 横屏和分屏的免费开源浏览器。应用使用 ArkTS、ArkUI Stage 与 ArkWeb，没有推荐资讯流、广告 SDK、付费入口或行为统计。使用时无需注册。第三方网站仍可能展示广告。

Cygnus 仅在 [GitHub](https://github.com/HLenu/Cygnus) 发布源码，已取消应用市场上架计划。如需在平板上使用，请按下文步骤自行构建和签名。

[改造方案](docs/Cygnus-plan.md) · [MIT 许可](LICENSE) · [上游与图标授权](NOTICE.md) · [English](README_en.md)

本平板版基于 OpenHarmony applications_browser 改造，本文档由 Cygnus 项目重写。

工程使用示例包名 `org.example.cygnus`，仅包含平板构建所需的模块、资源和测试。调试签名前请在 `AppScope/app.json5` 中填写自己的唯一包名。不同包名的应用使用独立的数据目录。

## 使用

- 主页中间可搜索或输入网址。点击“添加书签”，长按已有书签可改名、移动或删除。点击主页“隐私与数据”旁的调节按钮，可选择默认渐变、纯色、相册壁纸或本次窗口保持横屏。默认跟随系统旋转，分屏宽度由系统决定。
- **收起侧栏**　点击左上角“收起”，或在侧栏内向左滑动。点击悬浮工具栏最左侧的“展开”即可找回侧栏。宽度达到 840 vp 时，应用会在本机记住侧栏开合状态。窄窗口中侧栏改为临时抽屉，不改变宽窗口偏好。
- 侧栏分组显示当前标签和其他标签。四个快捷按钮可新建标签、回到主页、收藏或编辑书签、恢复关闭的普通标签。底部可切换普通标签、无痕标签和书签。
- **沉浸浏览**　点击侧栏的“沉浸”、工具栏的全屏图标或菜单中的“沉浸浏览”。全屏时网页占满窗口，系统决定多任务按钮和系统栏的可见性。点击边缘小箭头、从箭头向屏幕内滑动或按系统返回键可恢复原布局。切换标签、打开另一主机或聚焦地址栏时会恢复控件。
- **滑动阅读**　普通浏览时，向下阅读长网页会自动隐藏工具栏，往回滑一点或点小箭头即可恢复。手动进入沉浸后，滚动不会反复唤出工具栏。
- 悬浮工具栏默认在底部。如果挡住网页按钮，可在菜单选择“工具栏移到顶部”，本次窗口内随时可以移回。地址栏优先显示本机同一模式下的其他标签及书签，最多六条。提交搜索词后才会通过 HTTPS 访问 Bing。点击侧栏的书签图标可编辑已收藏的页面。打开网页后可在工具栏或菜单中点“分享网页”，由系统分享面板处理当前网页的标题和网址。
- 网页地址左侧的盾牌显示**本页被阻断的网络请求数**。点击可放行当前主机或恢复拦截。隐藏页面元素不增加这个数字。
- 在菜单中切换桌面版、手机版或自定义 UA。普通网页可按完整主机名记忆，选“跟随默认”移除此站点的覆盖。暗色渲染由 ArkWeb 实现，部分网站效果不同。
- “资源嗅探”合并当前文档与网络中可识别的 HTTP(S) 图片、音视频链接，最多 500 项。支持复制和在同模式新标签中打开。动态、临时或需登录的链接可能无法直接使用。
- 可在主页和菜单打开“隐私与数据”，查看数据说明、清理普通网页数据或阅读开源许可。应用只声明 `ohos.permission.INTERNET`，文件及照片通过系统选择器取得。

| 外接键盘 | 操作 |
| --- | --- |
| Ctrl+T | 在当前模式新建标签 |
| Ctrl+W | 关闭当前标签 |
| Ctrl+L | 聚焦并选中地址栏 |
| Ctrl+R | 刷新当前网页 |
| Ctrl+Shift+T | 恢复最近关闭的普通标签 |
| Ctrl+B | 展开或收起侧栏 |
| F11 | 进入或退出沉浸浏览 |
| Esc | 退出沉浸、恢复隐藏的工具栏或关闭侧栏抽屉 |

为降低内存占用，最多同时保留六个最近使用的网页实例。更早的页面再次激活时会按网址重新加载，网页表单、滚动位置及前进后退历史可能丢失。最近关闭的 25 个普通标签只保留在本次进程内。

### 玻璃材质与图标

侧栏、悬浮工具栏、搜索框、地址建议和设置面板共用 [Glass.ets](product/pad/src/main/ets/components/Glass.ets)。在支持沉浸材质的 HarmonyOS API 26 及以上设备上调用 `uiMaterial.ImmersiveMaterial` 和 `systemMaterial`，其他设备使用 ArkUI 背景模糊与半透明衬底。材质表现由设备能力及系统设置决定。[折纸天鹅图标](AppScope/resources/base/media/cygnus.jpg)使用 DevEco 构建输出的 512 × 512 版本。

### 规则和脚本

首次安装时规则列表为空，过滤器不会拦截请求或隐藏网页元素。在“广告拦截”中，你可以自行编写规则或导入 UTF-8 文本。选择“在线订阅”后，订阅地址框初始为空。输入或粘贴 HTTPS 列表地址，再点击“下载并订阅”。新添加的列表会自动启用，可随时停用或删除。

只有点击“更新”才会重新下载相应列表。单次下载上限为 5 MiB，更新失败会保留旧版。恢复备份会读取其中保存的列表和订阅地址，不会自动联网更新。

```text
||ads.example.org^
/banner-*.png$image,third-party
@@||ads.example.org/keep.js$script,domain=news.example.org
##.ad-banner
news.example.org##aside.sponsor
docs.example.org#@#.ad-banner
```

支持常用的域名和 URL 锚点、通配符、分隔符、资源类型、`domain=`、第三方限定、请求例外和元素隐藏例外。用户白名单优先，按完整主机名匹配。仅拦截子资源，主文档正常导航。第三方判断按常见域名后缀近似计算，资源类型由请求头及扩展名推断。复杂正则、脚本片段和扩展选择器等语法不在本版支持范围内，无法保证完整兼容所有订阅。

在“脚本与样式”中新建或导入 JS/CSS，可逐项编辑、开关、导出。示例只在匹配域名的顶层文档执行。

```js
// ==UserScript==
// @name 阅读宽度
// @match https://*.example.org/*
// @run-at document-end
// ==/UserScript==
document.body.style.maxWidth = '72rem'
```

支持 `@name`、多条 `@match` 及 `document-start`、`document-end`、`document-idle`。未指定匹配范围时编辑器默认覆盖全部 HTTP(S) 页面。新项目默认停用，请核对源码和范围后启用。不同项目由独立 ScriptItem 注入，普通运行错误与 Promise 拒绝隔离。用户代码在网页上下文运行，可访问网页数据。没有完整的油猴 GM API 或安全沙箱。启停或修改已生效的脚本会重建普通网页，建议先保存表单。

### 无痕与备份

无痕标签使用 ArkWeb 无痕分区，不参与关闭恢复，不注入用户脚本和样式。最后一个无痕标签关闭时尝试清理该分区的 Cookie 和站点数据。无痕不会隐藏 IP 地址，也不会撤销手动保存的书签、设置或导出文件。

“备份与恢复”可导出书签、JS、CSS、规则全文、订阅地址、白名单、UA 和显示设置。导入先校验并预览数量，确认后才替换配置。导入的脚本和样式全部关闭。本地壁纸保留，图片、网站登录信息和会话标签不写入备份。**导出文件未加密**，请妥善保管。文本文件和本地配置最大 32 MiB，单份脚本上限 1 Mi 字符。

## 来源与工程结构

从 [OpenHarmony applications_browser](https://github.com/openharmony/applications_browser/tree/da5725e86363942caf1848fe21fde4f0c70a4eeb) 的 `da5725e` 改造。上游系统应用名为 `com.ohos.browser`，Cygnus 以独立、可卸载的普通应用安装。保留上游共享模型与无痕清理服务，替换平板入口、主页、导航、网页容器、过滤和数据管理。默认构建的模块以根 `build-profile.json5` 为准。

| 位置 | 作用 |
| --- | --- |
| `AppScope/app.json5` | 示例包名 `org.example.cygnus`，版本 1.0.0，版本号 1000000 |
| `product/pad/src/main/ets/MainAbility/MainAbility.ets` | Stage 启动、窗口、ArkWeb 与 HTTP(S) Want |
| `product/pad/src/main/ets/pages/Index.ets` | 标签、快捷键、地址建议、持久化与侧面板 |
| `product/pad/src/main/ets/components`、`services` | 主页、WebPane、设置面板、标签控制器、文件选择与订阅 |
| `feature/browser_core/src/main/ets/viapad` | 规则、脚本、备份、地址和媒体纯逻辑，沿用开发时的目录名 |
| `common/pad.ets`、`feature/browser_core/pad.ets` | 两个本地 HAR 的精简导出入口 |
| `tests` | 直接测试 ArkTS 源文件的 Node 测试与本地测试页 |

## DevEco Studio 与自动调试签名

开发环境为 Windows、DevEco Studio 26、HarmonyOS SDK 26 和 OHPM 26。工程模型 6.1.0，最低兼容 HarmonyOS 5.0.3（API 15），目标 26.0.0（API 26）。

1. 打开包含 `AppScope`、根 `build-profile.json5` 和 `hvigorfile.ts` 的 **Cygnus 工程根目录**。若从源码压缩包开始，请先完整解压。不要单独打开 `product/pad`。
2. 在 SDK Manager 安装对应 HarmonyOS SDK、Toolchains 和 DevEco 配套工具。等待 Sync 和 OHPM 完成。选择产品 `default`、模块 `pad`、构建模式 `debug`。
3. 平板开启开发者模式与 USB 调试，通过数据线连接，解锁并允许该电脑调试。用 `hdc list targets` 确认是真机，无需启动模拟器。
4. 登录华为开发者账号。打开 **File → Project Structure → Project → Signing Configs**，选择 HarmonyOS 的 `default` 配置，勾选 **Automatically generate signature**，按界面完成设备注册并 Apply。不同版本菜单翻译可能略有差异。
5. 确认根 `build-profile.json5` 的 `app.signingConfigs` 已有本机生成的调试配置，且 `app.products` 中 `name: "default"` 的对象包含 `"signingConfig": "default"`。两处名称须一致。应用包名区分大小写，证书配套的 Profile 须匹配你选择的包名与目标设备。
6. 选择真机，运行 `pad`。源码分发版有意留空签名配置。请勿提交本机签名字段、密码、证书、私钥、Profile 或设备标识。构建后检查 `git diff -- build-profile.json5`。可在独立的本地调试副本完成自动签名。

## Windows 命令行构建与安装

在工程根目录打开 PowerShell。示例使用系统的 Program Files 目录。若 DevEco Studio 安装在其他位置，调整第一行。

```powershell
$studio = Join-Path $env:ProgramFiles 'Huawei\DevEco Studio'
$env:DEVECO_SDK_HOME = "$studio\sdk"
$env:JAVA_HOME = "$studio\jbr"
$env:Path = "$studio\tools\node;$studio\tools\ohpm\bin;$studio\tools\hvigor\bin;$studio\sdk\default\openharmony\toolchains;$env:Path"
ohpm install --all
hvigorw assembleHap
```

也可以按 DevEco 的平板模块参数构建。

```powershell
hvigorw --mode module -p module=pad@default -p product=default -p requiredDeviceType=tablet assembleHap --analyze=normal --parallel --incremental --daemon
```

完成调试签名后，安装并启动。只有一台设备连接时可使用以下命令，多台设备时在各条命令的 `hdc` 后加 `-t <目标设备>`。

```powershell
$bundle = (Get-Content -LiteralPath '.\AppScope\app.json5' -Encoding UTF8 |
    Where-Object { $_ -notmatch '^\s*//' } | ConvertFrom-Json).app.bundleName
hdc list targets
$hap = '.\product\pad\build\default\outputs\default\pad-default-signed.hap'
if (!(Test-Path -LiteralPath $hap)) { throw '未找到签名包，请检查 default 签名配置' }
hdc install -r $hap
hdc shell aa start -a MainAbility -b $bundle
hdc shell pidof $bundle
```

`-r` 是覆盖安装，要求原应用与新包签名兼容。签名不同应先核对包名和原签名，避免为排错直接卸载导致本地配置丢失。未签名构建只有 `pad-default-unsigned.hap`，无法按以上方式装到零售平板。

**若遇到 10906403 或找不到 Index.ets**，先检查错误路径对应的工程中是否同时存在 `product/pad/src/main/ets/pages/Index.ets` 和 `product/pad/src/main/resources/base/profile/main_pages.json`。后者应注册 `pages/Index`，MainAbility 加载同一路径。若打开的是旧调试副本，应同步完整源码并保留该副本独有的签名配置。确认源文件齐全后运行 `hvigorw clean`、`ohpm install --all` 和 `hvigorw assembleHap`。

## 测试

纯逻辑测试使用独立的 Node.js 24，已验证 24.20.0。直接加载以上 `.ets` 源文件，无 npm 依赖。此测试不替代 SDK 的 ArkTS 静态编译。

```powershell
node --version
node --import ./tests/register.mjs --test tests/*.test.mjs
```

在开发机运行 `node tests/device-fixture.mjs`，它仅监听本机 18943 端口。另开配置好 DevEco 路径的终端，连接测试平板。

```powershell
$bundle = (Get-Content -LiteralPath '.\AppScope\app.json5' -Encoding UTF8 |
    Where-Object { $_ -notmatch '^\s*//' } | ConvertFrom-Json).app.bundleName
hdc rport tcp:18943 tcp:18943
hdc shell aa start -a MainAbility -b $bundle -U http://127.0.0.1:18943/
```

空列表下，测试页应回报 `hidden=false`，两张图片都能加载。手动添加两行测试规则 `/cygnus-ad.svg` 和 `##.ad-banner` 后刷新，盾牌应显示 1，服务端只会收到一张图片请求，页面回报 `hidden=true`。放行本站或移除测试规则后刷新，两张图片应恢复加载并回报 `hidden=false`。

打开同一测试站点的 `http://127.0.0.1:18943/read`，输入一段测试文字。滑动长文后切换侧栏和沉浸模式，检查文档编号及表单内容保持不变，并确认普通浏览和沉浸浏览时工具栏的行为。

结束后运行 `hdc fport ls` 核对转发，执行 `hdc fport rm tcp:18943 tcp:18943`，在服务终端按 Ctrl+C 结束测试页。

## 本地 Release 构建（可选）

```powershell
hvigorw --mode project -p product=default -p buildMode=release assembleApp --no-daemon
Get-ChildItem -Path .\build\outputs\default -Filter *.app
```

当前入口模块 `product/pad/src/main/module.json5` 只声明 `tablet`，共享 HAR 可适配多种设备。

包内容检查脚本会核对包名、构建模式、版本、模块、权限、资源和敏感文件。Release 模式还会检查 APP 的两处设备列表和内部 HAP 的声明，确认入口模块仅面向平板。该脚本读取本地归档，不校验证书链。

```powershell
$app = Get-ChildItem -Path .\build\outputs\default -Filter '*-default-unsigned.app' | Select-Object -First 1
& .\tools\Test-CygnusPackage.ps1 -Path $app.FullName -Mode release
```

未配置签名时输出 `*-default-unsigned.app`，文件前缀与工程目录有关。该文件可用于检查构建结果。真机调试请使用上文的签名 HAP。

## 许可

HLenu 为 Cygnus 新增的代码及修改采用 **[MIT License](LICENSE)**。保留的 OpenHarmony 内容继续适用 [Apache 2.0](LICENSES/Apache-2.0.txt) 和 [ISC](LICENSES/ISC.txt)，具体范围见[来源和修改说明](NOTICE.md)。

折纸天鹅图标由个人版 Gemini 生成并编辑。[图标授权](LICENSES/Cygnus-Icon.txt)允许随项目和衍生版本复制、构建、分发，品牌和商标权利保留。请勿冒充官方版本。应用内可从“隐私与数据”查看全部许可。

第三方规则、站点内容和用户脚本由各自权利人授权。

[🦢](docs/user-agreement.md "那份从未弹出的用户协议")
