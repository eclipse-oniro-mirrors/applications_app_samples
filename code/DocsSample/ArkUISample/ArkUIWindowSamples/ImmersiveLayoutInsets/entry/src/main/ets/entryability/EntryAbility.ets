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
// [Start ImmersiveLayoutInsets_start]
import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN = 0xF811;

export default class EntryAbility extends UIAbility {
  // [StartExclude ImmersiveLayoutInsets_start]
  private mainWindow?: window.Window;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, '[Sample_ImmersiveLayoutInsets]', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, '[Sample_ImmersiveLayoutInsets]', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, '[Sample_ImmersiveLayoutInsets]', '%{public}s', 'Ability onDestroy');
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
    this.mainWindow?.offAvoidAreaInsetsChange();
    AppStorage.delete('mainWindow');
    hilog.info(DOMAIN, '[Sample_ImmersiveLayoutInsets]', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, '[Sample_ImmersiveLayoutInsets]', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, '[Sample_ImmersiveLayoutInsets]', '%{public}s', 'Ability onBackground');
  }
  // [EndExclude ImmersiveLayoutInsets_start]

  private async initializeMainWindow(windowStage: window.WindowStage): Promise<void> {
    try {
      this.mainWindow = windowStage.getMainWindowSync();
      AppStorage.setOrCreate('mainWindow', this.mainWindow);
      await this.mainWindow.setWindowLayoutFullScreen(true);
      this.initAvoidAreaInsets(this.mainWindow);
      const insetsCallback = (): void => {
        const insets: window.AvoidAreaInsets | undefined = this.mainWindow?.getAvoidAreaInsets();
        if (!insets) {
          return;
        }
        AppStorage.setOrCreate('topAvoidHeight', insets.top);
        AppStorage.setOrCreate('bottomAvoidHeight', insets.bottom);
        AppStorage.setOrCreate('leftAvoidWidth', insets.left);
        AppStorage.setOrCreate('rightAvoidWidth', insets.right);
      };
      this.mainWindow.onAvoidAreaInsetsChange(insetsCallback);
    } catch (err) {
      hilog.error(DOMAIN, '[Sample_ImmersiveLayoutInsets]', 'Failed to initialize avoid area insets listener. Cause: %{public}s', JSON.stringify(err));
    }
  }

  private initAvoidAreaInsets(win: window.Window): void {
    try {
      const insets: window.AvoidAreaInsets = win.getAvoidAreaInsets();
      AppStorage.setOrCreate('topAvoidHeight', insets.top);
      AppStorage.setOrCreate('bottomAvoidHeight', insets.bottom);
      AppStorage.setOrCreate('leftAvoidWidth', insets.left);
      AppStorage.setOrCreate('rightAvoidWidth', insets.right);
    } catch (err) {
      hilog.error(DOMAIN, '[Sample_ImmersiveLayoutInsets]', 'Failed to init avoid area insets. Cause: %{public}s', JSON.stringify(err));
    }
  }
}
// [End ImmersiveLayoutInsets_start]

// [Start RotationAdaptation_start]
class RotationEntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined = undefined;

  onWindowStageDestroy(): void {
    this.mainWindow?.offAvoidAreaInsetsChange();
  }

  private async initializeMainWindow(windowStage: window.WindowStage): Promise<void> {
    try {
      this.mainWindow = windowStage.getMainWindowSync();
      await this.mainWindow.setWindowLayoutFullScreen(true);

      // 初始获取避让区边衬并更新布局
      this.updateLayout();

      // 监听避让区边衬变化，旋转/折叠时窗口尺寸随之更新，在回调中获取最新窗口尺寸
      this.mainWindow.onAvoidAreaInsetsChange(() => {
        this.updateLayout();
      });
    } catch (err) {
      hilog.error(DOMAIN, '[Sample_RotationAdaptation]', 'Failed to initialize. Cause: %{public}s', JSON.stringify(err));
    }
  }

  // 统一的布局更新方法，使用最新的窗口尺寸和避让区边衬
  private updateLayout(): void {
    if (!this.mainWindow) {
      return;
    }
    const { width, height } = this.mainWindow.getWindowProperties().windowRect;
    const { top, left, right, bottom } = this.mainWindow.getAvoidAreaInsets();
    // 根据最新的尺寸和边衬计算布局，例如更新AppStorage供UI组件使用
    AppStorage.setOrCreate('windowWidth', width);
    AppStorage.setOrCreate('windowHeight', height);
    AppStorage.setOrCreate('topAvoidHeight', top);
    AppStorage.setOrCreate('bottomAvoidHeight', bottom);
    AppStorage.setOrCreate('leftAvoidWidth', left);
    AppStorage.setOrCreate('rightAvoidWidth', right);
  }
}
// [End RotationAdaptation_start]
