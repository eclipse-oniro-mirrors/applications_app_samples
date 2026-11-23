/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
// [Start ImmersiveLayout_start]
import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  // [StartExclude ImmersiveLayout_start]
  private mainWindow?: window.Window;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        return;
      }
      void this.initializeMainWindow(windowStage);
    });
  }

  onWindowStageDestroy(): void {
    this.mainWindow?.off('avoidAreaChange');
    AppStorage.delete('mainWindow');
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
    // [EndExclude ImmersiveLayout_start]

  private async initializeMainWindow(windowStage: window.WindowStage): Promise<void> {
    try {
      this.mainWindow = windowStage.getMainWindowSync();
      AppStorage.setOrCreate('mainWindow', this.mainWindow);
      await this.mainWindow.setWindowLayoutFullScreen(true);
      this.initSafeArea(this.mainWindow);
      // 精确避让方案：按避让区域类型逐类监听，回调携带类型和该类型的完整Rect（含left/top/width/height），
      // 可精确感知避让区的位置、尺寸及来源类型，便于按来源分别处理。
      this.mainWindow.on('avoidAreaChange', (option) => {
        switch (option.type) {
          // 状态栏避让区域：完整存储其topRect，保留位置(top)与尺寸(height)
          case window.AvoidAreaType.TYPE_SYSTEM: {
            const topRect = option.area.topRect;
            AppStorage.setOrCreate('systemTopRect', topRect);
            const topHeight = Math.max(topRect.height, AppStorage.get<number>('topAvoidHeight') ?? 0);
            AppStorage.setOrCreate('topAvoidHeight', topHeight);
            break;
          }
          // 挖孔区避让区域：完整存储其leftRect/rightRect，保留挖孔的精确位置与尺寸
          case window.AvoidAreaType.TYPE_CUTOUT: {
            AppStorage.setOrCreate('cutoutLeftRect', option.area.leftRect);
            AppStorage.setOrCreate('cutoutRightRect', option.area.rightRect);
            this.handleCutoutAvoidArea(option.area);
            break;
          }
          // 底部导航区避让区域：完整存储其bottomRect，保留位置(top)与尺寸(height)
          case window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR: {
            const bottomRect = option.area.bottomRect;
            AppStorage.setOrCreate('navigationBottomRect', bottomRect);
            const bottomHeight = Math.max(bottomRect.height, AppStorage.get<number>('bottomAvoidHeight') ?? 0);
            AppStorage.setOrCreate('bottomAvoidHeight', bottomHeight);
            break;
          }
          default: {
            break;
          }
        }
      });
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to initialize avoid area listener. Cause: %{public}s', JSON.stringify(err));
    }
  }

  private initSafeArea(win: window.Window): void {
    try {
      // 精确避让方案：按避让区域类型分别获取，每个类型返回完整Rect，可精确感知避让区的位置与尺寸
      // 获取状态栏避让区域
      const systemAvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      // 获取底部导航区避让区域
      const navigationAvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      // 获取挖孔区避让区域
      const cutoutAvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);

      // 完整存储各类型避让区的Rect，保留位置(left/top)与尺寸(width/height)
      AppStorage.setOrCreate('systemTopRect', systemAvoidArea.topRect);
      AppStorage.setOrCreate('navigationBottomRect', navigationAvoidArea.bottomRect);
      AppStorage.setOrCreate('cutoutLeftRect', cutoutAvoidArea.leftRect);
      AppStorage.setOrCreate('cutoutRightRect', cutoutAvoidArea.rightRect);

      AppStorage.setOrCreate('topAvoidHeight', systemAvoidArea.topRect.height);
      AppStorage.setOrCreate('bottomAvoidHeight', navigationAvoidArea.bottomRect.height);
      AppStorage.setOrCreate('leftAvoidWidth', 0);
      AppStorage.setOrCreate('rightAvoidWidth', 0);
      this.handleCutoutAvoidArea(cutoutAvoidArea);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to init safe area. Cause: %{public}s', JSON.stringify(err));
    }
  }

  private handleCutoutAvoidArea(cutoutAvoidArea: window.AvoidArea): void {
    if (cutoutAvoidArea.topRect.height > 0) {
      const topHeight = Math.max(AppStorage.get<number>('topAvoidHeight') ?? 0, cutoutAvoidArea.topRect.height);
      AppStorage.setOrCreate('topAvoidHeight', topHeight);
    }
    if (cutoutAvoidArea.bottomRect.height > 0) {
      const bottomHeight = Math.max(AppStorage.get<number>('bottomAvoidHeight') ?? 0, cutoutAvoidArea.bottomRect.height);
      AppStorage.setOrCreate('bottomAvoidHeight', bottomHeight);
    }
    if (cutoutAvoidArea.leftRect.width > 0) {
      AppStorage.setOrCreate('leftAvoidWidth', cutoutAvoidArea.leftRect.width);
    }
    if (cutoutAvoidArea.rightRect.width > 0) {
      AppStorage.setOrCreate('rightAvoidWidth', cutoutAvoidArea.rightRect.width);
    }
  }
}
// [End ImmersiveLayout_start]