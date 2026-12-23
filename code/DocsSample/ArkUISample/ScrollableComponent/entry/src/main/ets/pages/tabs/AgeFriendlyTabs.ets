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

// [Start age_friendly_tab]
import { ConfigurationConstant } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG: string = 'AgeFriendlyTabs';

// 如需作为页面入口，请取消@Entry的注释并删除export关键字
// @Entry
@Component
export struct AgeFriendlyTabs {
  @State fontColor: string = '#182431';
  @State selectedFontColor: string = '#007DFF';
  @State currentIndex: number = 0;
  @State currentFontSizeScale: string = '';
  @State showBuilderTab: boolean = false;
  @State fontSize: number = 15;

  showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (err) {
      hilog.error(DOMAIN, TAG, `showToast fail, message is ${(err as BusinessError).message}`);
    }
  }

  setFontScale(scale: number): void {
    try {
      this.getUIContext().getHostContext()?.getApplicationContext().setFontSizeScale(scale);
      this.currentFontSizeScale = String(scale);
      if (scale > 1) {
        this.fontSize = 8;
      } else {
        this.fontSize = 15;
      }
      hilog.info(DOMAIN, TAG, 'setFontSizeScale success.');
      this.showToast(`scale:${scale}, setFontSizeScale success.`);
    } catch (err) {
      let message = (err as BusinessError).message;
      hilog.error(DOMAIN, TAG, `setFontSizeScale fail, message is ${message}`);
      this.showToast(`scale:${scale}, err:${message}`);
    }
  }

  darkMode(isDarkMode: boolean): void {
    try {
      let colorMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      if (isDarkMode) {
        colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      }
      this.getUIContext().getHostContext()?.getApplicationContext().setColorMode(colorMode);
      hilog.info(DOMAIN, TAG, 'setColorMode success.');
    } catch (err) {
      let message = (err as BusinessError).message;
      hilog.error(DOMAIN, TAG, `setColorMode fail, message is ${message}`);
    }
  }

  build() {
    NavDestination() {
      Column() {
        Column() {
          Row() {
            Text(`current fontSizeScale:${this.currentFontSizeScale}`)
              .margin({ top: 5, bottom: 5 })
              .fontSize(this.fontSize)
          }

          Row() {
            Button('1.75')
              .margin({ top: 5, bottom: 5 })
              .fontSize(this.fontSize)
              .width('40%')
              .onClick(() => {
                this.setFontScale(1.75);
              })
            Button('2')
              .margin({ top: 5, bottom: 5 })
              .fontSize(this.fontSize)
              .width('40%')
              .onClick(() => {
                this.setFontScale(2);
              })
          }.margin({ top: 25 })

          Row() {
            Button('3.2')
              .margin({ top: 5, bottom: 5 })
              .fontSize(this.fontSize)
              .width('40%')
              .onClick(() => {
                this.setFontScale(3.2);
              })
            Button('1')
              .margin({ top: 5, bottom: 5 })
              .fontSize(this.fontSize)
              .width('40%')
              .onClick(() => {
                this.setFontScale(1);
              })
          }

          Row() {
            // app.string.Dark_mode资源文件中的value值为“深色模式”
            Button($r('app.string.Dark_mode'))
              .margin({ top: 5, bottom: 5 })
              .fontSize(this.fontSize)
              .width('40%')
              .onClick(() => {
                this.darkMode(true);
              })
            // app.string.Light_mode资源文件中的value值为“浅色模式”
            Button($r('app.string.Light_mode'))
              .margin({ top: 5, bottom: 5 })
              .fontSize(this.fontSize)
              .width('40%')
              .onClick(() => {
                this.darkMode(false);
              })
          }
        }.alignItems(HorizontalAlign.Start)

        Column() {
          Tabs({ barPosition: BarPosition.End }) {
            TabContent() {
              Column().width('100%').height('100%').backgroundColor(Color.Pink)
            }.tabBar(new BottomTabBarStyle($r('sys.media.ohos_app_icon'), 'OverLength'))
            TabContent() {
              Column().width('100%').height('100%').backgroundColor(Color.Yellow)
            }.tabBar(new BottomTabBarStyle($r('sys.media.ohos_app_icon'), 'SixLine'))
            TabContent() {
              Column().width('100%').height('100%').backgroundColor(Color.Blue)
            }.tabBar(new BottomTabBarStyle($r('sys.media.ohos_app_icon'), 'Blue'))
            TabContent() {
              Column().width('100%').height('100%').backgroundColor(Color.Green)
            }.tabBar(new BottomTabBarStyle($r('sys.media.ohos_app_icon'), 'Green'))
          }
          .vertical(false)
          .scrollable(true)
          .barMode(BarMode.Fixed)
          .onChange((index: number) => {
            hilog.info(DOMAIN, TAG, index.toString());
          })
          .width('100%')
          .backgroundColor(0xF1F3F5)
        }.width('80%').height(200)
        .margin({ top: 200 })
      }.width('100%')
    }
  }
}
// [End age_friendly_tab]