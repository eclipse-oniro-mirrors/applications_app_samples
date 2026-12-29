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
import type { TreeOptions, TreeResult } from 'libentry.so';

const OUTPUT_LIMIT: number = 2000;
const OCCLUSION_THRESHOLD_DEFAULT: number = 1.0;

@Entry
@Component
struct TreePage {
  @State visibleOnly: boolean = false;
  @State filterOccluded: boolean = false;
  @State occlusionThreshold: number = OCCLUSION_THRESHOLD_DEFAULT;
  @State filterLayout: boolean = false;
  @State interaction: boolean = false;
  @State accessibility: boolean = false;
  @State visual: boolean = false;
  @State functional: boolean = false;
  @State busy: boolean = false;
  @State active: boolean = false;
  @State status: string = 'idle';
  @State statsText: string = '';
  @State result: string = '';
  @State targetText: string = 'treeTarget';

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

  // [Start ui_tree_page_collect]
  // 采集入口：解析与统计在特性Native侧完成，页面直接消费回显的
  // 生效配置与统计结果，不同开关的差异性由此直接对比。
  // schema为协议版本常量（当前有效值26.1.0.1），非运行时解析结果。
  private async collect(asynchronous: boolean): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    const options: TreeOptions = {
      visibleOnly: this.visibleOnly, filterLayout: this.filterLayout,
      filterOccluded: this.filterOccluded, occlusionThreshold: this.occlusionThreshold,
      interaction: this.interaction, accessibility: this.accessibility,
      visual: this.visual, functional: this.functional
    };
    try {
      const result: TreeResult = asynchronous ? await nativeUi.collectTree(options) :
        nativeUi.collectTreeSync(options);
      if (!this.active) { return; }
      this.status = `schema=26.1.0.1; nodes=${result.stats.totalNodes}; visible=${result.config.treeMode}; ` +
        `layout=${result.config.filterLayout}; occluded=${result.config.filterOccluded}; ` +
        `threshold=${result.config.occlusionThreshold}`;
      this.statsText = `withInteraction=${result.stats.withInteraction}; ` +
        `withAccessibility=${result.stats.withAccessibility}; ` +
        `withVisual=${result.stats.withVisual}; withFunctional=${result.stats.withFunctional}`;
      this.result = result.json.slice(0, OUTPUT_LIMIT);
    } catch (error) {
      if (this.active) { this.status = `${error}`; }
    } finally {
      if (this.active) { this.busy = false; }
    }
  }
  // [End ui_tree_page_collect]

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text($r('app.string.tree_page_title'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        TextInput({ text: this.targetText, placeholder: $r('app.string.tree_input_placeholder') })
          .id('treeTarget')
          .accessibilityText($r('app.string.tree_target_a11y'))
          .onChange((value: string) => { this.targetText = value; })
        Text($r('app.string.tree_hidden_node'))
          .id('hiddenTarget')
          .visibility(Visibility.None)
        // 遮挡过滤演示：下面两行的Text分别被不透明层与不透明度0.5的层完全覆盖。
        // 被覆盖的节点需要把自身绘制裁剪到边界内（clip），
        // 否则框架无法判定它被完全遮挡。
        Text($r('app.string.occlusion_demo_title'))
          .fontSize(12)
          .fontColor(Color.Gray)
        Stack() {
          Text($r('app.string.occluded_opaque_label'))
            .id('occludedTarget')
            .fontSize(14)
            .clip(true)
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(Color.White)
        }
        .width('100%')
        .height(36)
        Stack() {
          Text($r('app.string.occluded_faint_label'))
            .id('occludedFaintTarget')
            .fontSize(14)
            .clip(true)
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(Color.White)
            .opacity(0.5)
        }
        .width('100%')
        .height(36)
        Column({ space: 6 }) {
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Checkbox, isOn: this.visibleOnly })
              .id('toggleVisibleOnly')
              .onChange((value: boolean) => {
                this.visibleOnly = value;
                // 遮挡过滤只支持可见树，关闭可见树时同步复位，避免留下不生效的选项。
                if (!value) {
                  this.filterOccluded = false;
                }
              })
            Text($r('app.string.option_visible_only'))
              .fontSize(14)
          }
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Checkbox, isOn: this.filterOccluded })
              .id('toggleFilterOccluded')
              .enabled(this.visibleOnly)
              .onChange((value: boolean) => { this.filterOccluded = value; })
            Text($r('app.string.option_filter_occluded'))
              .fontSize(14)
          }
          Row({ space: 8 }) {
            Text($r('app.string.option_occlusion_threshold'))
              .fontSize(14)
              .layoutWeight(1)
            Slider({ value: this.occlusionThreshold, min: 0, max: 1, step: 0.05 })
              .id('sliderOcclusionThreshold')
              .width(100)
              .enabled(this.visibleOnly && this.filterOccluded)
              .onChange((value: number) => { this.occlusionThreshold = value; })
            Text(this.occlusionThreshold.toFixed(2))
              .fontSize(14)
              .width(36)
              .textAlign(TextAlign.End)
          }
          Text($r('app.string.occlusion_hint'))
            .fontSize(12)
            .fontColor(Color.Gray)
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Checkbox, isOn: this.filterLayout })
              .id('toggleFilterLayout')
              .onChange((value: boolean) => { this.filterLayout = value; })
            Text($r('app.string.option_filter_layout'))
              .fontSize(14)
          }
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Checkbox, isOn: this.interaction })
              .id('toggleInteraction')
              .onChange((value: boolean) => { this.interaction = value; })
            Text($r('app.string.option_interaction'))
              .fontSize(14)
          }
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Checkbox, isOn: this.accessibility })
              .id('toggleAccessibility')
              .onChange((value: boolean) => { this.accessibility = value; })
            Text($r('app.string.option_accessibility'))
              .fontSize(14)
          }
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Checkbox, isOn: this.visual })
              .id('toggleVisual')
              .onChange((value: boolean) => { this.visual = value; })
            Text($r('app.string.option_visual'))
              .fontSize(14)
          }
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Checkbox, isOn: this.functional })
              .id('toggleFunctional')
              .onChange((value: boolean) => { this.functional = value; })
            Text($r('app.string.option_functional'))
              .fontSize(14)
          }
          Text($r('app.string.tree_config_caption'))
            .fontSize(12)
            .fontColor(Color.Gray)
        }
        .alignItems(HorizontalAlign.Start)
        Row({ space: 12 }) {
          Button($r('app.string.tree_sync_button'))
            .id('treeSyncButton')
            .enabled(!this.busy)
            .onClick(() => { this.collect(false); })
          Button($r('app.string.tree_async_button'))
            .id('treeAsyncButton')
            .enabled(!this.busy)
            .onClick(() => { this.collect(true); })
        }
        Text(this.status)
          .id('treeStatus')
          .fontSize(14)
          .fontColor(Color.Gray)
        Text(this.statsText)
          .id('treeStats')
          .fontSize(12)
          .fontColor(Color.Gray)
        Text(this.result)
          .id('treeResult')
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
    .id('treePageScroll')
    .height('100%')
    .width('100%')
  }
}
