# Cygnus 平板浏览器改造方案

基线为 [OpenHarmony applications_browser 的 da5725e](https://github.com/openharmony/applications_browser/tree/da5725e86363942caf1848fe21fde4f0c70a4eeb）。以下记录改造**之前**的配置。

| 位置 | 已核对的实现 | Cygnus 取舍 |
| --- | --- | --- |
| `product/entry/src/main/ets/MainAbility` | Stage 的 MainAbility 载入 MainPage，协调浏览页、通知、权限和系统服务 | 保留 Stage 生命周期、ArkWeb 初始化和 HTTP(S) Want，取消系统应用依赖 |
| `product/pad` 和 `product/pc` | 独立产品入口，pad 的 Index 仅显示占位文字 | 在 pad 实现默认产品，窗口宽度驱动标签栏、搜索和侧面板布局，允许分屏 |
| `feature/*` | browser_core 管标签、网页、设置与隐私，home、tab、web、bookmark、download、settings、security 和 commons 提供分路由界面 | 保留核心分层和无痕数据清理，在一页内组合主页、可收起的玻璃侧栏、悬浮地址栏与多标签 ArkWeb，拆出过滤、脚本和数据模块 |
| `common` | TabSession、BookmarkItem、RDB 仓库、BrowserUtils 等共享逻辑 | 复用模型和工具，统一可导出的用户数据，避免两套书签源 |
| `AppScope`、根构建文件 | 不可卸载的 com.ohos.browser，使用系统证书、OpenHarmony 26.0.0 编译、兼容与目标 API 23，Hvigor/OHPM 模型 6.1.0 | 改为可卸载的 org.example.cygnus，默认构建 pad，HarmonyOS 公共 SDK，交由开发者本机签名 |

## 实施和验收

1. 精简平板产品依赖，以普通应用权限构建。首页默认不访问网络，书签与壁纸由用户设置。
2. 新安装时规则列表为空。用户编写、导入或主动订阅后，让请求过滤器按列表预编译，优先处理用户放行和规则例外，分离 CSS 隐藏与请求数。脚本按页面匹配及生命周期注入，独立启停。
3. 接通站点 UA、暗色、无痕分区、媒体链接与本地备份。在同一套解析源码上跑纯逻辑测试，再用真实 SDK 构建并检查 HAP。记录需签名设备验证的交互。
