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

// [Start safe_area_expand_tabs_area]
// 用底部Tabs切换路线与收藏，观察页签栏背景如何延伸至系统导航区域。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
// 图片资源$r('app.media.coast')位于resources/base/media/coast.svg，单独编译请复制或替换为本地图片。
@Entry
@Component
struct TabsArea {
  @Builder
  route(title: ResourceStr, detail: ResourceStr) {
    Column({ space: 14 }) {
      Image($r('app.media.coast'))
        .width('100%')
        .height(260)
        .objectFit(ImageFit.Cover)
        .borderRadius(16)
      Text(title)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#173D3C')
      Text(detail)
        .fontSize(15)
        .fontColor('#365B57')
    }
    .alignItems(HorizontalAlign.Start)
    .padding(20)
    .width('100%')
    .height('100%')
    .backgroundColor('#F5F0E4')
  }

  build() {
    Tabs({ barPosition: BarPosition.End }) {
      TabContent() {
        this.route($r('app.string.explore_coast'), $r('app.string.boardwalk_routes'))
      }
      .tabBar($r('app.string.explore'))

      TabContent() {
        this.route($r('app.string.your_saved_routes'), $r('app.string.saved_lookout'))
      }
      .tabBar($r('app.string.saved'))
    }
    .id('route-tabs')
    // 页签栏背景可向接壤的底部避让区域延伸，页签文字仍避让系统导航区域。
    .barBackgroundColor('#90C9BB')
    .width('100%')
    .height('100%')
  }
}
// [End safe_area_expand_tabs_area]
