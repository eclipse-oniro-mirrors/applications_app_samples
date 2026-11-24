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
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const EMPTY_RECT: window.Rect = { left: 0, top: 0, width: 0, height: 0 };
const EMPTY_AVOID_AREA: window.AvoidArea = {
  topRect: EMPTY_RECT, bottomRect: EMPTY_RECT, leftRect: EMPTY_RECT, rightRect: EMPTY_RECT
};

@Entry
@Component
struct Index {
  // [StartExclude ImmersiveLayout_start]
  // 精确避让方案：按避让区域类型独立存储完整AvoidArea，保留各类型Rect的位置与尺寸
  @StorageProp('systemAvoidArea')
  systemAvoidArea: window.AvoidArea = EMPTY_AVOID_AREA;
  @StorageProp('cutoutAvoidArea')
  cutoutAvoidArea: window.AvoidArea = EMPTY_AVOID_AREA;
  @StorageProp('navigationAvoidArea')
  navigationAvoidArea: window.AvoidArea = EMPTY_AVOID_AREA;
  @StorageLink('mainWindow')
  mainWindow: window.Window | undefined = undefined;

  @State orientationText: string = 'Unknown';
  @State statusText: string = 'Rotate the device or use the buttons below to test avoid areas.';
  private text: string = 'Lorem ipsum dolor sit amet, consectetur adipiscing elit. '.repeat(10);

  // 同方向存在多类型避让时取较大值，体现"按类型独立持有、按需聚合"
  private topAvoid(): number {
    return Math.max(this.systemAvoidArea.topRect.height, this.cutoutAvoidArea.topRect.height);
  }
  private bottomAvoid(): number {
    return Math.max(this.navigationAvoidArea.bottomRect.height, this.cutoutAvoidArea.bottomRect.height);
  }
  private leftAvoid(): number {
    return Math.max(this.systemAvoidArea.leftRect.width, this.cutoutAvoidArea.leftRect.width);
  }
  private rightAvoid(): number {
    return Math.max(this.systemAvoidArea.rightRect.width, this.cutoutAvoidArea.rightRect.width);
  }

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
      hilog.info(DOMAIN, 'ImmersiveLayout', this.statusText);
      this.refreshOrientationText();
    } catch (err) {
      this.statusText = `setPreferredOrientation(${label}) failed: ${JSON.stringify(err)}`;
      hilog.error(DOMAIN, 'ImmersiveLayout', this.statusText);
    }
  }
  // [EndExclude ImmersiveLayout_start]
  build() {
    Column() {
      Row() {
        Text('Top Container')
          .fontSize(40)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .backgroundColor('#2786d9')
      .padding({
        top: this.getUIContext().px2vp(this.topAvoid()) + 10,
        bottom: 10,
        left: this.getUIContext().px2vp(this.leftAvoid()),
        right: this.getUIContext().px2vp(this.rightAvoid())
      })

      Scroll() {
        Column({ space: 12 }) {
          Row() {
            Text(this.text)
              .fontSize(20)
          }

          Divider()

          // 按类型独立展示各避让区Rect，可精确感知来源类型及其位置与尺寸
          Text(`SYSTEM  top=${this.systemAvoidArea.topRect.height} left=${this.systemAvoidArea.leftRect.width}`)
          Text(`CUTOUT  top=${this.cutoutAvoidArea.topRect.height} left=${this.cutoutAvoidArea.leftRect.width} right=${this.cutoutAvoidArea.rightRect.width}`)
          Text(`NAV     bottom=${this.navigationAvoidArea.bottomRect.height}`)

          Text(`preferredOrientation: ${this.orientationText}`)
          Text(this.statusText)
            .fontColor('#666666')

          Row({ space: 8 }) {
            Button('Auto Rotation')
              .layoutWeight(1)
              .onClick(() => {
                void this.setOrientation(window.Orientation.AUTO_ROTATION, 'AUTO_ROTATION');
              })

            Button('Portrait')
              .layoutWeight(1)
              .backgroundColor('#0A7A5A')
              .onClick(() => {
                void this.setOrientation(window.Orientation.PORTRAIT, 'PORTRAIT');
              })

            Button('Landscape')
              .layoutWeight(1)
              .backgroundColor('#AD5C00')
              .onClick(() => {
                void this.setOrientation(window.Orientation.LANDSCAPE, 'LANDSCAPE');
              })
          }
          .width('100%')
        }
        .width('100%')
      }
      .backgroundColor(Color.White)
      .padding(20)
      .borderRadius(15)
      .width('80%')
      .margin({
        left: this.getUIContext().px2vp(this.leftAvoid()),
        right: this.getUIContext().px2vp(this.rightAvoid())
      })
      .layoutWeight(1)

      Row() {
        Text('Bottom Container')
          .fontSize(40)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .backgroundColor('#96dffa')
      .padding({
        top: 10,
        bottom: this.getUIContext().px2vp(this.bottomAvoid()) + 10,
        left: this.getUIContext().px2vp(this.leftAvoid()),
        right: this.getUIContext().px2vp(this.rightAvoid())
      })
    }
    .width('100%')
    .height('100%')
    .padding({
      left: this.getUIContext().px2vp(this.leftAvoid()),
      right: this.getUIContext().px2vp(this.rightAvoid())
    })
    .alignItems(HorizontalAlign.Center)
    .backgroundColor('#d5d5d5')
    .justifyContent(FlexAlign.SpaceBetween)
  }
}
// [End ImmersiveLayout_start]
