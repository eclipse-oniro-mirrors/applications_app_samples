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

// [Start safe_area_expand_columns]
// 在横屏分栏页切换左栏路线图的延伸，观察右栏文字和按钮的位置。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
// 图片资源$r('app.media.trail_map')位于resources/base/media/trail_map.svg，单独编译请复制或替换为本地图片。
@Entry
@Component
struct Columns {
  @State extended: boolean = false;
  @State saved: boolean = false;

  build() {
    Row() {
      Stack({ alignContent: Alignment.TopStart }) {
        Image($r('app.media.trail_map'))
          .width(LayoutPolicy.matchParent)
          .height(LayoutPolicy.matchParent)
          .objectFit(ImageFit.Cover)
          .id('route-map')
          // 省略方向参数时默认选择所有边。本例传入显式空数组关闭布局延伸。
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
            this.extended ? [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM] : [])
        Text($r('app.string.coastal_reserve'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1C4C46')
          .padding(10)
          .backgroundColor('#EBF5EF')
          .borderRadius(8)
          .margin(14)
      }
      .layoutWeight(3)
      .height('100%')

      Column({ space: 12 }) {
        Text($r('app.string.route_details'))
          .fontSize(12)
          .fontColor('#436A62')
        Text($r('app.string.north_lookout'))
          .fontSize(27)
          .fontWeight(FontWeight.Bold)
          .fontColor('#173D3C')
        Text($r('app.string.column_route_stats'))
          .fontSize(15)
          .fontColor('#365B57')
        Text($r('app.string.column_route_intro'))
          .fontSize(15)
          .fontColor('#435A54')
        Button(this.saved ? $r('app.string.route_saved') : $r('app.string.save_route'))
          .id('save-route')
          .backgroundColor('#256B64')
          .onClick(() => {
            this.saved = !this.saved;
          })
        Button(this.extended ? $r('app.string.map_extended') : $r('app.string.map_safe'))
          .id('map-toggle')
          .backgroundColor('#D1E9E0')
          .fontColor('#173D3C')
          .onClick(() => {
            this.extended = !this.extended;
          })
      }
      .layoutWeight(2)
      .height('100%')
      .padding(20)
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#F5F0E4')
    }
    .width('100%')
    .height('100%')
  }
}
// [End safe_area_expand_columns]
