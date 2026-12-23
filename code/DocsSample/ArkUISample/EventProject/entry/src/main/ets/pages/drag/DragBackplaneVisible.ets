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

// [Start drag_backplane_visible_head]
import { unifiedDataChannel, uniformTypeDescriptor } from '@kit.ArkData';
// [End drag_backplane_visible_head]

export const dragBackplaneVisibleRoutePrefix: string = 'dragBackplaneVisible';

@Entry
@Component
export struct DragBackplaneVisibleExample {
  @Consume pathStack: NavPathStack;
  @State statusText: string = '状态：等待拖拽';

  build() {
    NavDestination() {
      Column({ space: 12 }) {
        Text(this.statusText)
          .width('100%')
          .fontSize(14)

        // [Start drag_backplane_visible_source]
        Column() {
          Text('拖拽源')
            .fontWeight(FontWeight.Medium)
        }
          .width(140)
          .height(90)
          .backgroundColor('rgb(240,250,255)')
          .border({ color: Color.Black, width: 1 })
          .justifyContent(FlexAlign.Center)
          .draggable(true)
          .onDragStart((event: DragEvent) => {
            // 拖拽发起时隐藏拖拽背板：跳过过渡动效，拖拽背板从第0帧开始不显示
            event.setDragWindowVisible(false);
            let plainText: unifiedDataChannel.PlainText = new unifiedDataChannel.PlainText();
            plainText.textContent = 'drag backplane visible test data';
            event.setData(new unifiedDataChannel.UnifiedData(plainText));
            this.statusText = '状态：拖拽发起，拖拽背板已隐藏';
          })
        // [End drag_backplane_visible_source]

        // [Start drag_backplane_visible_target]
        Column() {
          Text('拖拽目标')
            .fontWeight(FontWeight.Medium)
        }
          .width('100%')
          .height(120)
          .backgroundColor('#DCDCDC')
          .border({ color: Color.Black, width: 1 })
          .justifyContent(FlexAlign.Center)
          .allowDrop([uniformTypeDescriptor.UniformDataType.TEXT])
          .onDragEnter((event: DragEvent) => {
            // 拖拽点进入目标组件范围，拖拽背板立即隐藏
            event.setDragWindowVisible(false);
            this.statusText = '状态：拖入目标区域，拖拽背板已隐藏';
          })
          .onDragLeave(() => {
            // 拖拽点离开目标组件范围，拖拽背板自动恢复显示
            this.statusText = '状态：离开目标区域，拖拽背板已恢复显示';
          })
          .onDrop(() => {
            // 拖拽结束，拖拽背板恢复显示
            this.statusText = '状态：拖拽结束，拖拽背板已恢复显示';
          })
        // [End drag_backplane_visible_target]
      }
      .width('100%')
      .padding(16)
    }
    .backgroundColor('#f1f3f5')
    .title('', {
      backgroundBlurStyle: BlurStyle.COMPONENT_THICK,
      barStyle: BarStyle.STACK
    })
    .title($r('app.string.Pages_Index_DragBackplaneVisible'))
  }
}
