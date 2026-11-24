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
      // 精确避让方案：按避让区域类型监听，回调携带类型和该类型的完整AvoidArea，可精确感知避让区的位置与尺寸
      this.mainWindow.on('avoidAreaChange', (option) => {
        switch (option.type) {
          case window.AvoidAreaType.TYPE_SYSTEM:
            AppStorage.setOrCreate('systemAvoidArea', option.area);
            break;
          case window.AvoidAreaType.TYPE_CUTOUT:
            AppStorage.setOrCreate('cutoutAvoidArea', option.area);
            break;
          case window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR:
            AppStorage.setOrCreate('navigationAvoidArea', option.area);
            break;
          default:
            break;
        }
      });
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to initialize avoid area listener. Cause: %{public}s', JSON.stringify(err));
    }
  }

  private initSafeArea(win: window.Window): void {
    try {
      // 按避让区域类型分别获取，每个类型返回完整AvoidArea，保留位置与尺寸
      AppStorage.setOrCreate('systemAvoidArea', win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM));
      AppStorage.setOrCreate('cutoutAvoidArea', win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT));
      AppStorage.setOrCreate('navigationAvoidArea', win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR));
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to init safe area. Cause: %{public}s', JSON.stringify(err));
    }
  }
}
// [End ImmersiveLayout_start]