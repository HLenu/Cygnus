# Cygnus

Cygnus 1.0.0 is a free, open-source tablet browser built with ArkTS, the ArkUI Stage model and ArkWeb. It is based on [OpenHarmony applications_browser](https://github.com/openharmony/applications_browser/tree/da5725e86363942caf1848fe21fde4f0c70a4eeb). This repository uses the sample bundle ID `org.example.cygnus`. Set your own unique ID in `AppScope/app.json5` before signing.

The left sidebar separates normal tabs, private tabs and bookmarks. Tap Collapse or swipe left on the sidebar to hide it. Tap the leftmost toolbar button to reopen it, or use Ctrl+B to toggle it. Cygnus remembers the wide-window setting on this device. At widths below 840 vp the sidebar opens as a temporary drawer.

Scroll down a long page to hide the floating toolbar. Scroll back up or tap the small chevron to bring it back. For uninterrupted reading, press F11 or choose immersive browsing in the sidebar or menu. Tap the chevron, swipe inward from it, press Back or Esc, or press F11 again to return to the previous layout. The system controls which system bars remain visible. You can move the toolbar to the top of the window from the menu.

Supported devices on API 26 or later use HarmonyOS immersive material. Other devices use ArkUI backdrop blur with a translucent tint. Sharing a page passes the page title and URL to the system share sheet.

Open the project root in DevEco Studio with the HarmonyOS 26 SDK. Select the `default` product and `pad` module, sync OHPM dependencies and configure your own automatic debug signing for a physical tablet. From a DevEco terminal, run `ohpm install --all` followed by `hvigorw assembleHap`. Install the signed output with `hdc install -r product/pad/build/default/outputs/default/pad-default-signed.hap`. Launch with `hdc shell aa start -a MainAbility -b <your-bundle-name>` after substituting the bundle ID configured in `AppScope/app.json5`.

The checkout contains no developer signing configuration. Market distribution requires a separate release signature. See the [Chinese build and test guide](README.md), [design notes](docs/Cygnus-plan.md), [project attribution](NOTICE.md) and [license](LICENSE).

Cygnus does not serve ads, charge fees or collect analytics. Websites, the Bing search service and optional filter subscriptions make network requests. Review scripts before enabling them. Backups are unencrypted. Private tabs use separate web storage and disable user scripts and styles.

New installations start with no filter lists. Write your own rules or import a local UTF-8 file. To subscribe online, type or paste an HTTPS list address into the empty field and confirm the download. Newly added lists are enabled immediately. You can disable or remove them at any time. Updates are manual. Restoring a backup reads the saved lists and addresses without contacting the list providers.

## Licenses

Cygnus changes are licensed under [Apache License 2.0](LICENSE). The upstream manifests for `common` and `feature/browser_core` specify the [ISC License](LICENSES/ISC.txt). Both texts are available in the app under Privacy and Data. See [NOTICE.md](NOTICE.md) for the upstream declarations and the origin of the swan icon, which was generated from a text prompt and edited with Gemini.
