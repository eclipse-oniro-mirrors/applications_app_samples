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

import { NodeContent } from '@kit.ArkUI';
import nativeUi from 'libentry.so';

const MAX_LOG_ENTRIES: number = 30;
// 传0表示关注全部9类交互事件（TAP/CLICK/LONG_PRESS/PAN/PINCH/ROTATION/SWIPE/DRAG/TOUCH）。
const ALL_INTERACTION_EVENTS: number = 0;

interface GestureRecord {
  json: string;
}

@Entry
@Component
struct GesturePage {
  @State registered: boolean = false;
  @State status: string = '';
  @State events: GestureRecord[] = [];

  /** Hosts the native anchor node that provides the ArkUI context of this page. */
  private anchorContent: NodeContent = new NodeContent();

  aboutToAppear(): void {
    nativeUi.attach(this.anchorContent, this.getUIContext());
  }

  aboutToDisappear(): void {
    if (this.registered) {
      const code: number = nativeUi.unregisterInteractionObserver();
      if (code === 0) {
        this.registered = false;
      }
    }
    nativeUi.detach();
  }

  private register(): void {
    const code: number = nativeUi.registerInteractionObserver(ALL_INTERACTION_EVENTS, (json: string) => {
      // 回调中的JSON为拷贝副本，ArkTS侧留存需再行拷贝（这里仅做展示）。
      this.onEvent(json);
    });
    this.registered = code === 0;
    this.status = `code=${code}`;
  }

  private unregister(): void {
    const code: number = nativeUi.unregisterInteractionObserver();
    this.status = `code=${code}`;
    if (code === 0) {
      this.registered = false;
    }
  }

  private onEvent(json: string): void {
    const record: GestureRecord = { json: json };
    this.events.unshift(record);
    if (this.events.length > MAX_LOG_ENTRIES) {
      this.events.splice(MAX_LOG_ENTRIES);
    }
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text($r('app.string.gesture_page_title'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Text($r('app.string.gesture_page_intro'))
          .fontSize(14)
          .fontColor(Color.Gray)
        Row({ space: 12 }) {
          Button($r('app.string.gesture_register_button'))
            .id('gestureRegisterButton')
            .enabled(!this.registered)
            .onClick(() => { this.register(); })
          Button($r('app.string.gesture_unregister_button'))
            .id('gestureUnregisterButton')
            .enabled(this.registered)
            .onClick(() => { this.unregister(); })
        }
        Text(this.status)
          .id('gestureStatus')
          .fontSize(12)
          .fontColor(Color.Gray)
        Text($r('app.string.gesture_area_hint'))
          .fontSize(12)
          .fontColor(Color.Blue)
        Column()
          .id('gestureArea')
          .width('100%')
          .height(120)
          .backgroundColor($r('app.color.scroll_area_background'))
          .borderRadius(8)
        Row({ space: 12 }) {
          Text($r('app.string.gesture_event_count', this.events.length))
            .fontSize(14)
            .layoutWeight(1)
          Button($r('app.string.gesture_clear_log_button'))
            .id('gestureClearLogButton')
            .onClick(() => { this.events = []; })
        }
        .width('100%')
        List({ space: 4 }) {
          ForEach(this.events, (record: GestureRecord, index: number) => {
            ListItem() {
              Text(record.json)
                .id(`gestureItem${index}`)
                .fontSize(10)
                .fontColor(Color.Gray)
                .maxLines(3)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .padding(6)
                .backgroundColor($r('app.color.event_record_background'))
                .borderRadius(4)
            }
          }, (record: GestureRecord, index: number) => `${index}_${record.json.length}`)
        }
        .id('gestureEventList')
        .height(220)
        .width('100%')
        .padding(4)
        .border({ width: 1, color: $r('app.color.panel_border_color') })
        .borderRadius(8)
        // Hosts the native anchor node. The wrapper keeps it invisible; ContentSlot itself has no
        // size attributes.
        Row() {
          ContentSlot(this.anchorContent)
        }
        .width(1)
        .height(1)
      }
      .alignItems(HorizontalAlign.Start)
      .padding(16)
    }
    .height('100%')
    .width('100%')
  }
}
