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

'use static'
// [Start onscreen_import]
import onScreen from '@ohos.multimodalAwareness.onScreen';
// [End onscreen_import]
import {
  Entry,
  Text,
  Column,
  ColumnOptions,
  Row,
  RowOptions,
  Component,
  Button,
  TextInput,
  TextAlign,
  HorizontalAlign,
  FontWeight,
  ClickEvent
} from '@ohos.arkui.component';
import { State } from '@ohos.arkui.stateManagement';

// 直播助手 declarePageInfo / updatePageInfo

const OWN_BUNDLE_NAME: string = 'com.example.livedemo';

@Entry
@Component
struct Index {
  @State appName: string = 'LiveAssistant';
  @State sessionId: string = '20261221001';
  @State pageKey: string = '';
  @State resultMsg: string = '尚未调用';

  // [Start onscreen_page_info]
  private buildPageInfo(liveStatus: onScreen.OnscreenLiveStatus): onScreen.OnscreenPageInfo | undefined {
    let sessionId: long;
    try {
      sessionId = Long.parseInt(this.sessionId.trim(), 10);
    } catch(err) {
      this.resultMsg = 'sessionId 必须为数字';
      return undefined;
    }
    const info: onScreen.OnscreenPageInfo = {
      bundleName: OWN_BUNDLE_NAME, // 必填
      appName: this.appName, // 必填
      sessionId: sessionId, // 必填
      items: [
        {
          itemInfo: {
            itemName: onScreen.OnscreenPageItemName.LIVE,
            itemType: onScreen.OnscreenPageItemType.ONSCREEN_SCENARIO,
            liveStatus: liveStatus // 可选
          }
        }
      ]
    };
    return info;
  }
  // [End onscreen_page_info]

  // [Start onscreen_declare]
  private async doDeclare(): Promise<void> {
    try {
      const info: onScreen.OnscreenPageInfo | undefined =
        this.buildPageInfo(onScreen.OnscreenLiveStatus.START);
      if (info === undefined) {
        return;
      }
      const key: string = await onScreen.declarePageInfo(info);
      this.pageKey = key;
      this.resultMsg = `declare success, key: ${key}`;
    } catch (err) {
      this.resultMsg = `declare failed, ${JSON.stringify(err)}`;
    }
  }

  // [End onscreen_declare]

  // [Start onscreen_update]
  private async doUpdate(liveStatus: onScreen.OnscreenLiveStatus): Promise<void> {
    if (this.pageKey === '') {
      this.resultMsg = '请先 declare 获取 key';
      return;
    }
    const info: onScreen.OnscreenPageInfo | undefined = this.buildPageInfo(liveStatus);
    if (info === undefined) {
      return;
    }
    const entry: onScreen.OnscreenPageInfoEntry = {
      key: this.pageKey,
      info: info
    };
    try {
      await onScreen.updatePageInfo([entry]);
      this.resultMsg = `update success, liveStatus: ${liveStatus}`;
    } catch (err) {
      this.resultMsg = `update failed, ${JSON.stringify(err)}`;
    }
  }
  // [End onscreen_update]

  build() {
    Column({ space: 16 } as ColumnOptions) {
      Text('直播信息上报示例')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .margin({ top: 40 })

      Text('declarePageInfo 声明页面直播信息，返回系统生成的 key; \nupdatePageInfo 按 key 更新直播状态')
        .fontSize(13)
        .fontColor(0x999999)
        .textAlign(TextAlign.Center)

      Column({ space: 10 } as ColumnOptions) {
        Row({ space: 8 } as RowOptions) {
          Text('appName').fontSize(14).width(90)
          TextInput({ text: this.appName })
            .height(40)
            .layoutWeight(1)
            .onChange((v: string) => {
              this.appName = v;
            })
        }
        .width('100%')

        Row({ space: 8 } as RowOptions) {
          Text('sessionId').fontSize(14).width(90)
          TextInput({ text: this.sessionId })
            .height(40)
            .layoutWeight(1)
            .onChange((v: string) => {
              this.sessionId = v;
            })
        }
        .width('100%')

        Text(`bundleName 固定为应用自身包名： ${OWN_BUNDLE_NAME}`)
          .fontSize(12)
          .fontColor(0x666666)
          .width('100%')
      }
      .width('90%')
      .padding(16)
      .borderRadius(12)
      .backgroundColor(0xf5f5f5)

      Button('声明直播信息（declarePageInfo）')
        .width('90%')
        .height(44)
        .backgroundColor(0x317aff)
        .onClick((_e: ClickEvent) => {
          this.doDeclare();
        })

      Row({ space: 10 } as RowOptions) {
        Button('开播(Start)')
          .layoutWeight(1)
          .height(40)
          .backgroundColor(0x27ba2b)
          .fontSize(14)
          .onClick((_e: ClickEvent) => {
            this.doUpdate(onScreen.OnscreenLiveStatus.START);
          })
        Button('暂停(Pause)')
          .layoutWeight(1)
          .height(40)
          .backgroundColor(0xe8a000)
          .fontSize(14)
          .onClick((_e: ClickEvent) => {
            this.doUpdate(onScreen.OnscreenLiveStatus.PAUSE);
          })
        Button('停播(Stop)')
          .layoutWeight(1)
          .height(40)
          .backgroundColor(0xe84045)
          .fontSize(14)
          .onClick((_e: ClickEvent) => {
            this.doUpdate(onScreen.OnscreenLiveStatus.STOP);
          })
      }
      .width('90%')

      Column({ space: 6 } as ColumnOptions) {
        Text('调用结果').fontSize(13).fontColor(0x666666)
        Text(this.resultMsg)
          .fontSize(15)
          .fontColor(0x333333)
      }
      .width('90%')
      .padding(16)
      .borderRadius(12)
      .backgroundColor(0xf5f5f5)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
  }
}
