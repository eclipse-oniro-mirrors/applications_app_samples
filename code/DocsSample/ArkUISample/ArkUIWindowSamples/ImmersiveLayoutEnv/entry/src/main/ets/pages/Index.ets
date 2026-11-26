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
// [Start ImmersiveLayoutEnv_start]
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0xF811;
// 额外内边距：在避让区padding基础上增加的安全间距
const EXTRA_PADDING: number = 10;

@Entry
@Component
struct Index {
  @Env(SystemProperties.WINDOW_AVOID_AREA) avoidAreasVp: window.UIEnvWindowAvoidAreaInfoVP;
  @StorageProp('topAvoidHeight')
  topAvoidHeight: number = 0;
  @StorageProp('bottomAvoidHeight')
  bottomAvoidHeight: number = 0;
  @StorageProp('leftAvoidWidth')
  leftAvoidWidth: number = 0;
  @StorageProp('rightAvoidWidth')
  rightAvoidWidth: number = 0;
  @StorageLink('mainWindow')
  mainWindow: window.Window | undefined = undefined;
// [End ImmersiveLayoutEnv_start]
// [StartExclude ImmersiveLayoutEnv3_start]
  @State orientationText: string = 'Unknown';
  @State statusText: string = 'Rotate the device or use the buttons below to test avoid areas and cutout handling.';

  private text: string = 'Lorem ipsum dolor sit amet, consectetur adipiscing elit. '.repeat(10);

  aboutToAppear(): void {
    this.refreshOrientationText();
  }

  private refreshOrientationText(): void {
    if (!this.mainWindow) {
      this.orientationText = 'Window unavailable';
      return;
    }

    try {
      this.orientationText = `${this.mainWindow.getPreferredOrientation()}`;
    } catch (err) {
      this.orientationText = `Read orientation failed: ${JSON.stringify(err)}`;
    }
  }

  private async setOrientation(orientation: window.Orientation, label: string): Promise<void> {
    if (!this.mainWindow) {
      this.statusText = 'Main window is unavailable.';
      return;
    }

    try {
      await this.mainWindow.setPreferredOrientation(orientation);
      this.statusText = `setPreferredOrientation(${label}) success`;
      hilog.info(DOMAIN, '[Sample_ImmersiveLayoutEnv]', this.statusText);
      this.refreshOrientationText();
    } catch (err) {
      this.statusText = `setPreferredOrientation(${label}) failed: ${JSON.stringify(err)}`;
      hilog.error(DOMAIN, '[Sample_ImmersiveLayoutEnv]', this.statusText);
    }
  }
// [EndExclude ImmersiveLayoutEnv3_start]
// [Start ImmersiveLayoutEnv3_start]
  build() {
    Column() {
      Row() {
        Text($r('app.string.top_container'))
          .fontSize(40)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .backgroundColor($r('app.color.top_container_background'))
      .padding({
        top: this.avoidAreasVp.statusBar.topRect.height + EXTRA_PADDING,
        bottom: EXTRA_PADDING,
        left: this.avoidAreasVp.cutout.leftRect.width,
        right: this.avoidAreasVp.cutout.rightRect.width
      })

      // [StartExclude ImmersiveLayoutEnv3_start]
      Scroll() {
        Column({ space: 12 }) {
          Row() {
            Text(this.text)
              .fontSize(20)
          }

          Divider()

          Text(`topAvoidHeight: ${this.topAvoidHeight}`)
          Text(`bottomAvoidHeight: ${this.bottomAvoidHeight}`)
          Text(`leftAvoidWidth: ${this.leftAvoidWidth}`)
          Text(`rightAvoidWidth: ${this.rightAvoidWidth}`)
          Text(`preferredOrientation: ${this.orientationText}`)
          Text(this.statusText)
            .fontColor($r('app.color.secondary_text_color'))

          Row({ space: 8 }) {
            Button($r('app.string.auto_rotation'))
              .layoutWeight(1)
              .onClick(() => {
                void this.setOrientation(window.Orientation.AUTO_ROTATION, 'AUTO_ROTATION');
              })

            Button($r('app.string.portrait'))
              .layoutWeight(1)
              .backgroundColor($r('app.color.portrait_button_background'))
              .onClick(() => {
                void this.setOrientation(window.Orientation.PORTRAIT, 'PORTRAIT');
              })

            Button($r('app.string.landscape'))
              .layoutWeight(1)
              .backgroundColor($r('app.color.landscape_button_background'))
              .onClick(() => {
                void this.setOrientation(window.Orientation.LANDSCAPE, 'LANDSCAPE');
              })
          }
          .width('100%')

          Text($r('app.string.cutout_test_hint'))
            .fontColor($r('app.color.secondary_text_color'))
        }
        .width('100%')
      }
      .backgroundColor(Color.White)
      .padding(20)
      .borderRadius(15)
      .width('80%')
      // [EndExclude ImmersiveLayoutEnv3_start]
      .margin({
        left: this.avoidAreasVp.cutout.leftRect.width,
        right: this.avoidAreasVp.cutout.rightRect.width
      })
      .layoutWeight(1)

      Row() {
        Text($r('app.string.bottom_container'))
          .fontSize(40)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .backgroundColor($r('app.color.bottom_container_background'))
      .padding({
        top: EXTRA_PADDING,
        bottom: this.avoidAreasVp.navigationIndicator.bottomRect.height + EXTRA_PADDING,
        left: this.avoidAreasVp.cutout.leftRect.width,
        right: this.avoidAreasVp.cutout.rightRect.width
      })
    }
    .width('100%')
    .height('100%')
    .padding({
      left: this.avoidAreasVp.cutout.leftRect.width,
      right: this.avoidAreasVp.cutout.rightRect.width
    })
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.page_background'))
    .justifyContent(FlexAlign.SpaceBetween)
  }
}
// [End ImmersiveLayoutEnv3_start]
