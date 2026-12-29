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

const DEMO_IMAGE_SIZE: number = 96;

// AppStorage键：与演示入口页共享步骤进度与置顶展示。
const KEY_DEMO_LOG: string = 'demoLog';
const KEY_DEMO_OP: string = 'demoOp';
const KEY_DEMO_EXPECT: string = 'demoExpect';

@Entry
@Component
struct DemoStagePage {
  @StorageLink(KEY_DEMO_LOG) demoLog: string = '';
  @StorageLink(KEY_DEMO_OP) demoOp: string = '';
  @StorageLink(KEY_DEMO_EXPECT) demoExpect: string = '';
  @State inputText: string = '';

  /**
   * 演示舞台页的内容挂载点：锚点节点与重建的原生节点树都挂载在这里。
   * 注入的点击跳转到本页面后，演示在本页面继续直至重建完成。
   */
  private stageContent: NodeContent = new NodeContent();

  aboutToAppear(): void {
    // 占位：挂载推迟到 onPageShow，保证锚点挂载时页面已完成渲染
    // （采集树完整，也作为自动演示的跳转完成信号）。
  }

  onPageShow(): void {
    // 替换式重挂：本页面成为当前锚点与重建挂载目标。
    nativeUi.attach(this.stageContent, this.getUIContext());
  }

  aboutToDisappear(): void {
    // 离开舞台页即收敛：停止演示并清理锚点与重建节点。
    nativeUi.stopAutoDemo();
    nativeUi.detach();
  }

  build() {
    Column() {
      // 置顶固定区：当前操作与预期结果，不随内容滚动（与入口页同布局）。
      Text(this.demoOp)
        .id('demoStageOp')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(Color.Black)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ left: 16, right: 16, top: 8 })
      Text(this.demoExpect)
        .id('demoStageExpect')
        .fontSize(12)
        .fontColor(Color.Gray)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 4 })
      Divider().strokeWidth(1)
      Scroll() {
        Column({ space: 12 }) {
        Text($r('app.string.demo_stage_title'))
          .id('rebuildStageMark')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Text($r('app.string.demo_stage_intro'))
          .fontSize(14)
          .fontColor(Color.Gray)
        Text($r('app.string.demo_section_steps'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .margin({ top: 8 })
        Text(this.demoLog)
          .id('demoStageLog')
          .fontSize(11)
          .fontColor(Color.Gray)
          .width('100%')
        // 采集内容与重建内容并列对比布局。
        Text($r('app.string.demo_section_compare'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .margin({ top: 8 })
        Row({ space: 8 }) {
          // 左列：采集源内容（注入后的真实界面，步骤⑥⑦的采集目标）。
          Column({ space: 6 }) {
            Text($r('app.string.demo_text_headline'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
            TextInput({ text: this.inputText, placeholder: $r('app.string.demo_input_placeholder') })
              .id('demoInput')
              .fontSize(12)
              .onChange((value: string) => { this.inputText = value; })
            Text($r('app.string.demo_text_line1'))
              .id('demoText1')
              .fontSize(13)
              .maxLines(1)
            Text($r('app.string.demo_text_line2'))
              .id('demoText2')
              .fontSize(13)
              .maxLines(1)
            Image($rawfile('ndk_image_source.png'))
              .id('demoImage')
              .width(DEMO_IMAGE_SIZE)
              .height(DEMO_IMAGE_SIZE)
              .objectFit(ImageFit.Contain)
              .borderRadius(8)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .padding(6)
          .borderRadius(8)
          .backgroundColor($r('app.color.source_panel_background'))

          // 右列：重建输出（步骤⑧原生节点重建后的精选内容+图片）。
          Column({ space: 4 }) {
            Text($r('app.string.demo_section_rebuild'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
            Column() {
              ContentSlot(this.stageContent)
            }
            .id('rebuildOutput')
            .width('100%')
            .constraintSize({ minHeight: 200 })
            .borderRadius(8)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .padding(6)
          .borderRadius(8)
          .backgroundColor($r('app.color.rebuild_output_background'))
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        }
        .alignItems(HorizontalAlign.Start)
        .padding(16)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .height('100%')
    .width('100%')
  }
}
