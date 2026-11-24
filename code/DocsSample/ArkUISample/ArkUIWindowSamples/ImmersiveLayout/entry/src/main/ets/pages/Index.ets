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
import { window, display } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const EMPTY_RECT: window.Rect = { left: 0, top: 0, width: 0, height: 0 };
const EMPTY_AVOID_AREA: window.AvoidArea = {
  topRect: EMPTY_RECT, bottomRect: EMPTY_RECT, leftRect: EMPTY_RECT, rightRect: EMPTY_RECT
};

// 精确避让方案：从完整AvoidArea提取四方向padding，利用Rect的位置字段（top/left）精确计算
// 屏幕边缘到避让区内边缘的距离，区别于避让区边衬方案仅取height/width
const extractPadding = (area: window.AvoidArea): window.AvoidAreaInsets => {
  const w = display.getDefaultDisplaySync().width;
  const h = display.getDefaultDisplaySync().height;
  return {
    top: area.topRect.height > 0 ? area.topRect.height + area.topRect.top : 0,
    bottom: area.bottomRect.height > 0 ? h - area.bottomRect.top : 0,
    left: area.leftRect.width > 0 ? area.leftRect.left + area.leftRect.width : 0,
    right: area.rightRect.width > 0 ? w - area.rightRect.left : 0,
  };
};

@Entry
@Component
struct Index {
  // [StartExclude ImmersiveLayout_start]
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

  // 各类型避让区按方位精确计算padding，同方向多类型取较大值合并
  private topAvoid(): number {
    return Math.max(extractPadding(this.systemAvoidArea).top, extractPadding(this.cutoutAvoidArea).top);
  }
  private bottomAvoid(): number {
    return Math.max(extractPadding(this.navigationAvoidArea).bottom, extractPadding(this.cutoutAvoidArea).bottom);
  }
  private leftAvoid(): number {
    return Math.max(extractPadding(this.systemAvoidArea).left, extractPadding(this.cutoutAvoidArea).left);
  }
  private rightAvoid(): number {
    return Math.max(extractPadding(this.systemAvoidArea).right, extractPadding(this.cutoutAvoidArea).right);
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

          // 精确感知挖孔区域的位置与尺寸
          Text(`CUTOUT leftRect: left=${this.cutoutAvoidArea.leftRect.left}, top=${this.cutoutAvoidArea.leftRect.top}, width=${this.cutoutAvoidArea.leftRect.width}, height=${this.cutoutAvoidArea.leftRect.height}`)
          Text(`CUTOUT rightRect: left=${this.cutoutAvoidArea.rightRect.left}, top=${this.cutoutAvoidArea.rightRect.top}, width=${this.cutoutAvoidArea.rightRect.width}, height=${this.cutoutAvoidArea.rightRect.height}`)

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
