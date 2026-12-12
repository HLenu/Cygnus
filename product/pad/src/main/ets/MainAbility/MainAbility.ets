// SPDX-License-Identifier: MIT
import { UIAbility, Want } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'
import { webview } from '@kit.ArkWeb'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { bindBrowserContext } from 'common'
import { IncognitoWebDataCleaner } from 'browser_core'

export default class MainAbility extends UIAbility {
  onCreate(want: Want): void {
    bindBrowserContext(this.context)
    this.onNewWant(want)
  }

  onNewWant(want: Want): void {
    const uri: string = (want.uri ?? '').trim()
    if (/^https?:\/\/[^/\s]+/i.test(uri)) {
      AppStorage.setOrCreate('viaExternalUrl', uri)
    }
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    webview.WebviewController.initializeWebEngine()
    stage.getMainWindowSync().setWindowLayoutFullScreen(false).catch((): void => {
      hilog.warn(0, 'Cygnus', 'Could not set window insets')
    })
    stage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0, 'Cygnus', 'Cannot load browser window, code %{public}d', err.code)
      }
    })
  }

  onDestroy(): void {
    IncognitoWebDataCleaner.getInstance().purgeIncognitoWebData()
  }
}
