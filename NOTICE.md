# 项目来源

Cygnus 基于 [OpenHarmony applications_browser](https://github.com/openharmony/applications_browser/tree/da5725e86363942caf1848fe21fde4f0c70a4eeb) 的平板产品改造。此仓库保留平板工程所需的代码和资源，使用独立的 Git 历史。

改动包括普通应用的 Stage 入口、ArkWeb 标签管理、平板界面、沉浸浏览、规则与脚本管理、本地备份以及相关测试。工程使用示例包名，签名由各开发者自行配置。

## 代码与许可

[上游工程清单](https://github.com/openharmony/applications_browser/blob/da5725e86363942caf1848fe21fde4f0c70a4eeb/bundle.json)声明 Apache License 2.0。Cygnus 的代码改造采用 [Apache License 2.0](LICENSE)。下列两个本地模块沿用上游清单中的 ISC 标记。

| 上游模块及原始声明 | Cygnus 保留的代码 |
| --- | --- |
| [common](https://github.com/openharmony/applications_browser/blob/da5725e86363942caf1848fe21fde4f0c70a4eeb/common/oh-package.json5) | 书签、标签页等数据模型及共享工具 |
| [feature/browser_core](https://github.com/openharmony/applications_browser/blob/da5725e86363942caf1848fe21fde4f0c70a4eeb/feature/browser_core/oh-package.json5) | 无痕网页数据清理服务 |

[ISC 许可文本](LICENSES/ISC.txt)中的授权和免责声明取自 [SPDX 的 ISC 文本](https://spdx.org/licenses/ISC.html)。以上版本未为这两个模块单列版权人和年份。文件开头的来源和权属说明由 Cygnus 补充，原代码的权利归各自权利人所有。

再分发时请保留适用的许可文本及版权声明。应用内可在“隐私与数据”中查阅[随包提供的两份许可](product/pad/src/main/resources/rawfile/LICENSE.txt)。

## 应用图标

[折纸天鹅图标](AppScope/resources/base/media/cygnus.jpg)由项目方提供，原始素材由文字提示生成，后经 Gemini 调整。代码许可不单独授予图标或品牌使用权。
