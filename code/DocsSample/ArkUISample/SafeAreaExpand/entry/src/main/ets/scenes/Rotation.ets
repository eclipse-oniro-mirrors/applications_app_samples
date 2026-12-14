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

// [Start safe_area_expand_rotation]
// 旋转窗口，对比两个方向下路线背景的覆盖范围、卡片位置和内容区尺寸。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
// 图片资源$r('app.media.trail_map')位于resources/base/media/trail_map.svg，单独编译请复制或替换为本地图片。
@Entry
@Component
struct Rotation {
  @State viewportWidth: number = 0;
  @State viewportHeight: number = 0;
  @State saved: boolean = false;

  @Builder
  map() {
    Image($r('app.media.trail_map'))
      .syncLoad(true)
      .width('100%')
      .height('100%')
      .objectFit(ImageFit.Cover)
  }

  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Column({ space: 8 }) {
        Text($r('app.string.north_lookout'))
          .fontSize(25)
          .fontWeight(FontWeight.Bold)
          .fontColor('#183B39')
        Text($r('app.string.window_content', this.viewportWidth, this.viewportHeight))
          .fontSize(14)
          .fontColor('#335D58')
          .id('window-size')
        Button(this.saved ? $r('app.string.route_saved') : $r('app.string.save_route'))
          .backgroundColor('#256B64')
          .onClick(() => {
            this.saved = !this.saved;
          })
      }
      .alignItems(HorizontalAlign.Start)
      .padding(16)
      .margin(16)
      .borderRadius(14)
      .backgroundColor('#F7F3E8')
    }
    .width('100%')
    .height('100%')
    // 背景随窗口变化覆盖接壤的边，路线卡片继续按当前安全区域布局。
    .background(this.map(), { ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.ALL] })
    .onAreaChange((_, area) => {
      this.viewportWidth = Math.round(Number(area.width));
      this.viewportHeight = Math.round(Number(area.height));
    })
  }
}
// [End safe_area_expand_rotation]
