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

// [Start safe_area_expand_custom_tabs]
// 在Stack中叠放内容和自定义底部页签栏，让页签栏的背景延伸到窗口底边。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
// 图片资源$r('app.media.trail_map')位于resources/base/media/trail_map.svg，单独编译请复制或替换为本地图片。
@Entry
@Component
struct CustomTabs {
  @State showSaved: boolean = false;

  @Builder
  tab(title: ResourceStr, savedTab: boolean) {
    Button(title)
      .id(savedTab ? 'custom-saved' : 'custom-explore')
      .width(108)
      .fontColor(this.showSaved === savedTab ? Color.White : '#123D38')
      .backgroundColor(this.showSaved === savedTab ? '#1E635A' : '#C4E6DD')
      .onClick(() => {
        this.showSaved = savedTab;
      })
  }

  build() {
    Column() {
      Column({ space: 14 }) {
        Image($r('app.media.trail_map'))
          .width('100%')
          .height(265)
          .objectFit(ImageFit.Cover)
          .borderRadius(16)
        Text(!this.showSaved ? $r('app.string.explore_routes') : $r('app.string.saved_routes'))
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#173D3C')
        Text(!this.showSaved ? $r('app.string.coastal_reserve') : $r('app.string.saved_lookout'))
          .fontSize(15)
          .fontColor('#365B57')
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .layoutWeight(1)
      .padding(20)

      Row({ space: 16 }) {
        this.tab($r('app.string.explore'), false)
        this.tab($r('app.string.saved'), true)
      }
      .width('100%')
      .height(68)
      .justifyContent(FlexAlign.Center)
      // 将Row的背景延伸方向限定在底部，页签按钮继续按Row原有的布局定位。
      .background('#90C9BB', { ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM] })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F5F0E4')
  }
}
// [End safe_area_expand_custom_tabs]
