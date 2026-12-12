# 项目来源

Cygnus 基于 [OpenHarmony applications_browser](https://github.com/openharmony/applications_browser/tree/da5725e86363942caf1848fe21fde4f0c70a4eeb) 的平板产品改造。此仓库保留平板工程所需的代码和资源，使用独立的 Git 历史。

改动包括普通应用的 Stage 入口、ArkWeb 标签管理、平板界面、沉浸浏览、规则与脚本管理、本地备份以及相关测试。工程使用示例包名，签名由各开发者自行配置。

## 代码与许可

**HLenu 为 Cygnus 新增的代码、文档、测试及对原有文件的修改采用 [MIT License](LICENSE)。** 分发时请保留对应的版权和许可声明。上游已有内容继续适用其原有许可，既有版本的授权不受本次变更影响。

| 来源 | 范围 | 许可 |
| --- | --- | --- |
| Cygnus | 新的平板入口、重写的主页、ArkWeb 组件、服务、两个 `pad.ets` 入口、`feature/browser_core/src/main/ets/viapad/`、测试和检查工具 | [MIT](LICENSE) |
| [上游工程](https://github.com/openharmony/applications_browser/blob/da5725e86363942caf1848fe21fde4f0c70a4eeb/bundle.json) | 沿用的工程结构、构建配置、平板产品和应用资源中的上游内容 | [Apache License 2.0](LICENSES/Apache-2.0.txt) |
| [common](https://github.com/openharmony/applications_browser/blob/da5725e86363942caf1848fe21fde4f0c70a4eeb/common/oh-package.json5) | 上游共享模型、工具及资源 | [ISC](LICENSES/ISC.txt) |
| [feature/browser_core](https://github.com/openharmony/applications_browser/blob/da5725e86363942caf1848fe21fde4f0c70a4eeb/feature/browser_core/oh-package.json5) | 上游无痕数据清理服务及资源 | [ISC](LICENSES/ISC.txt) |

混合文件及模块中的 `AND` 表示应遵守各部分适用的许可。纯新增文件按文件头的 SPDX 标识或上表区分。[ISC 授权和免责条款](LICENSES/ISC.txt)取自 [SPDX](https://spdx.org/licenses/ISC.html)。该上游版本未单列这两个模块的版权人或年份，来源说明由 Cygnus 补充。

## 对上游文件的修改

代码与配置文件头标明了 Cygnus 的修改。相对于 `da5725e`，平板入口和中英文 README 已重写。构建配置改用平板产品与本地 HAR，移除系统签名依赖。`BrowserRouterBridge.ets` 将同步路由错误传给 Promise 调用方。

对严格 JSON 资源及工具生成文件，按路径列出变更，保持规定的数据格式。

| 文件 | Cygnus 的变更 |
| --- | --- |
| `AppScope/resources/base/element/string.json` | 应用名改为 Cygnus |
| `product/pad/src/main/resources/base/element/color.json` | 设置深色启动背景 |
| `product/pad/src/main/resources/base/element/string.json` | 改用 Cygnus 模块描述，去除旧入口标签 |
| `feature/browser_core/src/main/resources/base/element/string.json`、`feature/browser_core/src/main/resources/en_US/element/string.json` | 精简上游中英文资源 |
| `oh-package-lock.json5`、`feature/browser_core/oh-package-lock.json5` | OHPM 按当前本地依赖生成锁文件 |

## 应用图标

[折纸天鹅](AppScope/resources/base/media/cygnus.jpg)由项目方使用个人版 Gemini 文生图后再编辑。按[图标使用许可](LICENSES/Cygnus-Icon.txt)，可随项目及其衍生版本复制、展示、构建和分发。保留品牌和商标权利，不得冒充官方或虚假表示获得认可。

应用内可在“隐私与数据”中查看[开源许可和图标授权](product/pad/src/main/resources/rawfile/LICENSE.txt)。

## English summary

HLenu's additions and modifications to Cygnus are licensed under [MIT](LICENSE). Retained OpenHarmony material remains subject to its original [Apache 2.0](LICENSES/Apache-2.0.txt) or [ISC](LICENSES/ISC.txt) terms as identified above. Keep the applicable notices when redistributing the project. The [icon permission](LICENSES/Cygnus-Icon.txt) allows redistribution with Cygnus and its derivatives. Branding and trademark rights are reserved. Do not present a fork as an official release.
