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

const DOMAIN = 0xF811;

export default class EntryAbility extends UIAbility {
  // [StartExclude ImmersiveLayout_start]
  private mainWindow?: window.Window;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, '[Sample_ImmersiveLayout]', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, '[Sample_ImmersiveLayout]', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, '[Sample_ImmersiveLayout]', '%{public}s', 'Ability onDestroy');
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
    this.mainWindow?.off('windowSizeChange');
    AppStorage.delete('mainWindow');
    hilog.info(DOMAIN, '[Sample_ImmersiveLayout]', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, '[Sample_ImmersiveLayout]', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, '[Sample_ImmersiveLayout]', '%{public}s', 'Ability onBackground');
  }
    // [EndExclude ImmersiveLayout_start]

  private async initializeMainWindow(windowStage: window.WindowStage): Promise<void> {
    try {
      this.mainWindow = windowStage.getMainWindowSync();
      AppStorage.setOrCreate('mainWindow', this.mainWindow);
      await this.mainWindow.setWindowLayoutFullScreen(true);
      this.initSafeArea(this.mainWindow);
      // 精确避让方案：按需只监听挖孔避让区，回调携带类型和该类型的完整AvoidArea，可精确感知避让区的位置与尺寸
      this.mainWindow.on('avoidAreaChange', (option) => {
        if (option.type === window.AvoidAreaType.TYPE_CUTOUT) {
          AppStorage.setOrCreate('cutoutAvoidArea', option.area);
        }
      });

      // 旋转/折叠开合时多种避让区同时变化，avoidAreaChange每次只回调一种类型会产生中间态，
      // 通过windowSizeChange一次性重新查询挖孔避让区，确保各方向避让值同步更新
      this.mainWindow.on('windowSizeChange', () => {
        if (!this.mainWindow) {
          return;
        }
        try {
          AppStorage.setOrCreate('cutoutAvoidArea',
            this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT));
        } catch (err) {
          hilog.error(DOMAIN, '[Sample_ImmersiveLayout]',
            'Failed to refresh cutout area on size change. Cause: %{public}s', JSON.stringify(err));
        }
      });
    } catch (err) {
      hilog.error(DOMAIN, '[Sample_ImmersiveLayout]',
        'Failed to initialize avoid area listener. Cause: %{public}s', JSON.stringify(err));
    }
  }

  private initSafeArea(win: window.Window): void {
    try {
      // 按需只获取挖孔避让区，返回完整AvoidArea，保留位置与尺寸
      AppStorage.setOrCreate('cutoutAvoidArea', win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT));
    } catch (err) {
      hilog.error(DOMAIN, '[Sample_ImmersiveLayout]', 'Failed to init safe area. Cause: %{public}s', JSON.stringify(err));
    }
  }
}
// [End ImmersiveLayout_start]