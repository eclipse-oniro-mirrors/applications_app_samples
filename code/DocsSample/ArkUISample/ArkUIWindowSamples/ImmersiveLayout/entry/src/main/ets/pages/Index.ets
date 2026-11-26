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

const DOMAIN = 0xF811;
// 额外内边距：在避让区padding基础上增加的安全间距
const EXTRA_PADDING: number = 10;
const EMPTY_RECT: window.Rect = { left: 0, top: 0, width: 0, height: 0 };
const EMPTY_AVOID_AREA: window.AvoidArea = {
  topRect: EMPTY_RECT, bottomRect: EMPTY_RECT, leftRect: EMPTY_RECT, rightRect: EMPTY_RECT
};

// 精确避让方案：从完整AvoidArea提取四方向padding，利用Rect的位置字段精确计算
// 窗口边缘到避让区内边缘的距离，区别于避让区边衬方案仅取height/width
const extractPadding = (area: window.AvoidArea, winWidth: number, winHeight: number): window.AvoidAreaInsets => {
  return {
    top: area.topRect.height > 0 ? area.topRect.height + area.topRect.top : 0,
    bottom: area.bottomRect.height > 0 ? winHeight - area.bottomRect.top : 0,
    left: area.leftRect.width > 0 ? area.leftRect.left + area.leftRect.width : 0,
    right: area.rightRect.width > 0 ? winWidth - area.rightRect.left : 0,
  };
};

@Entry
@Component
struct Index {
  // [StartExclude ImmersiveLayout_start]
  @StorageProp('cutoutAvoidArea') @Watch('updatePadding')
  cutoutAvoidArea: window.AvoidArea = EMPTY_AVOID_AREA;
  @StorageLink('mainWindow') @Watch('updatePadding')
  mainWindow: window.Window | undefined = undefined;

  @State orientationText: string = 'Unknown';
  @State statusText: string = 'Rotate the device or use the buttons below to test avoid areas.';
  @State private padding: window.AvoidAreaInsets = { top: 0, bottom: 0, left: 0, right: 0 };
  private text: string = 'Lorem ipsum dolor sit amet, consectetur adipiscing elit. '.repeat(10);

  // 从挖孔避让区按方位精确计算padding
  private winWidth(): number {
    return this.mainWindow?.getWindowProperties().windowRect.width ?? 0;
  }
  private winHeight(): number {
    return this.mainWindow?.getWindowProperties().windowRect.height ?? 0;
  }
  private updatePadding(): void {
    this.padding = extractPadding(this.cutoutAvoidArea, this.winWidth(), this.winHeight());
  }

  aboutToAppear(): void {
    this.refreshOrientationText();
    this.updatePadding();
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
      hilog.info(DOMAIN, '[Sample_ImmersiveLayout]', this.statusText);
      this.refreshOrientationText();
    } catch (err) {
      this.statusText = `setPreferredOrientation(${label}) failed: ${JSON.stringify(err)}`;
      hilog.error(DOMAIN, '[Sample_ImmersiveLayout]', this.statusText);
    }
  }
  // [EndExclude ImmersiveLayout_start]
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
        top: this.getUIContext().px2vp(this.padding.top) + EXTRA_PADDING,
        bottom: EXTRA_PADDING,
        left: this.getUIContext().px2vp(this.padding.left),
        right: this.getUIContext().px2vp(this.padding.right)
      })

      // [StartExclude ImmersiveLayout_start]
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
        }
        .width('100%')
      }
      .backgroundColor(Color.White)
      .padding(20)
      .borderRadius(15)
      .width('80%')
      // [EndExclude ImmersiveLayout_start]
      .margin({
        left: this.getUIContext().px2vp(this.padding.left),
        right: this.getUIContext().px2vp(this.padding.right)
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
        bottom: this.getUIContext().px2vp(this.padding.bottom) + EXTRA_PADDING,
        left: this.getUIContext().px2vp(this.padding.left),
        right: this.getUIContext().px2vp(this.padding.right)
      })
    }
    .width('100%')
    .height('100%')
    .padding({
      left: this.getUIContext().px2vp(this.padding.left),
      right: this.getUIContext().px2vp(this.padding.right)
    })
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.page_background'))
    .justifyContent(FlexAlign.SpaceBetween)
  }
}
// [End ImmersiveLayout_start]
