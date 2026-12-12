// SPDX-License-Identifier: MIT
import { uiMaterial } from '@kit.ArkUI'
import { deviceInfo } from '@kit.BasicServicesKit'
import { hilog } from '@kit.PerformanceAnalysisKit'

export enum GlassKind {
  Sidebar,
  Toolbar,
  Sheet
}

// A dedicated background node keeps the native material independent of the content and its tint.
@Component
export struct Glass {
  @Prop kind: GlassKind
  @Prop radius: number
  private nativeMaterial?: uiMaterial.ImmersiveMaterial

  aboutToAppear(): void {
    if (deviceInfo.apiAvailable('26.0.0')) {
      if (canIUse('SystemCapability.ArkUI.ArkUI.Full') && uiMaterial.isImmersiveMaterialSupported() &&
        uiMaterial.getMaterialInfo().state !== uiMaterial.MaterialState.DISABLE) {
        this.nativeMaterial = new uiMaterial.ImmersiveMaterial({
          style: this.kind === GlassKind.Sidebar ? uiMaterial.ImmersiveStyle.THIN :
            (this.kind === GlassKind.Sheet ? uiMaterial.ImmersiveStyle.THICK : uiMaterial.ImmersiveStyle.REGULAR),
          materialColor: this.kind === GlassKind.Sidebar ? '#3FF2F7FF' : '#50FFFFFF',
          applyShadow: true, lightEffect: { color: '#EEFFFFFF' }
        })
      }
    }
    if (this.kind === GlassKind.Sidebar) {
      hilog.info(0, 'CygnusGlass', 'System immersive material %{public}s', this.nativeMaterial ? 'on' : 'off')
    }
  }

  build() {
    Stack() {
      // Some rendering tiers leave web text sharp under the system material.
      Column().width('100%').height('100%').borderRadius(this.radius)
        .backdropBlur(this.kind === GlassKind.Sidebar ? 48 : 36)
      if (deviceInfo.apiAvailable('26.0.0')) {
        if (this.nativeMaterial) {
          Column().width('100%').height('100%').borderRadius(this.radius).systemMaterial(this.nativeMaterial)
        }
      }
      // Keep text legible even over a dark wallpaper or when the OS reduces transparency.
      Column().width('100%').height('100%').borderRadius(this.radius)
        .linearGradient({ angle: 160,
          colors: [[this.kind === GlassKind.Sheet ? '#ECFBFCFE' : (this.kind === GlassKind.Toolbar ?
            '#D3FFFFFF' : '#95F2F7FE'), 0], [this.kind === GlassKind.Sheet ? '#E5F5F8FC' :
            (this.kind === GlassKind.Toolbar ? '#BCF7F9FD' : '#8CF2F6FB'), 1]] })
        .border({ width: 0.8, color: '#CFFFFFFF', radius: this.radius })
        .shadow({ radius: this.kind === GlassKind.Sidebar ? 16 : 23, offsetY: 5, color: '#25344A64' })
    }.width('100%').height('100%').position({ x: 0, y: 0 }).hitTestBehavior(HitTestMode.None)
  }
}
