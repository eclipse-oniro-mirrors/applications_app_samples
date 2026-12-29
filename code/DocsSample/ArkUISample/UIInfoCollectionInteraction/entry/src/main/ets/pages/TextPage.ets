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

const OUTPUT_LIMIT: number = 2000;

@Entry
@Component
struct TextPage {
  @State busy: boolean = false;
  @State active: boolean = false;
  @State updated: boolean = false;
  @State status: string = 'idle';
  @State result: string = '';

  /** Hosts the native anchor node that provides the ArkUI context of this page. */
  private anchorContent: NodeContent = new NodeContent();

  aboutToAppear(): void {
    this.active = true;
    nativeUi.attach(this.anchorContent, this.getUIContext());
  }

  aboutToDisappear(): void {
    this.active = false;
    nativeUi.detach();
  }

  // 采集入口：接口在UI线程同步执行，返回页面文本JSON字符串。
  private collect(): void {
    if (this.busy) { return; }
    this.busy = true;
    this.status = 'pending';
    try {
      const json: string = nativeUi.collectPageText();
      if (!this.active) { return; }
      this.status = 'ok';
      this.result = json.slice(0, OUTPUT_LIMIT);
    } catch (error) {
      if (this.active) { this.status = `${error}`; }
    } finally {
      if (this.active) { this.busy = false; }
    }
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text($r('app.string.text_page_title'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Text($r('app.string.text_page_intro'))
          .fontSize(14)
          .fontColor(Color.Gray)
        // 先切换文本再采集：同一帧内修改并采集可能读不到刚更新的文字。
        Text(this.updated ? $r('app.string.text_sample_updated') : $r('app.string.text_sample_initial'))
          .id('textSample')
          .fontSize(16)
        Row({ space: 12 }) {
          Button($r('app.string.text_switch_button'))
            .id('textSwitchButton')
            .onClick(() => { this.updated = !this.updated; })
          Button($r('app.string.text_collect_button'))
            .id('textCollectButton')
            .enabled(!this.busy)
            .onClick(() => { this.collect(); })
        }
        Text(this.status)
          .id('textStatus')
          .fontSize(14)
          .fontColor(Color.Gray)
        Text(this.result)
          .id('textResult')
          .fontSize(12)
          .fontColor(Color.Gray)
          .maxLines(20)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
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
