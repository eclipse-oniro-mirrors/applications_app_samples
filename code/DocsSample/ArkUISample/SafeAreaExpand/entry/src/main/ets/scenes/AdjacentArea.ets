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

// [Start safe_area_expand_adjacent_area]
// 切换父容器的普通内边距，观察顶部延伸如何沿连续邻接的避让区域累计。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
const ORDINARY_GAP: number = 24;

@Entry
@Component
struct AdjacentArea {
  @State addGap: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Stack({ alignContent: Alignment.Top }) {
        Column()
          .id('extended-strip')
          .width(LayoutPolicy.matchParent)
          .height(92)
          .backgroundColor('#8BCDE4')
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])

        Column({ space: 12 }) {
          Text($r('app.string.adjacent_title'))
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
          Button(this.addGap ? $r('app.string.remove_gap') : $r('app.string.add_gap'))
            .id('toggle-gap')
            .onClick(() => {
              this.addGap = !this.addGap;
            })
        }
        .width('100%')
        .height(LayoutPolicy.matchParent)
        .justifyContent(FlexAlign.Center)
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      // 普通内边距在顶部形成间隔，阻断与外层避让区域的连续邻接。
      .padding({ top: this.addGap ? ORDINARY_GAP : 0 })
      .safeAreaPadding({ top: 32 })
      .backgroundColor('#F1D7A5')
    }
    .width('100%')
    .height('100%')
    .safeAreaPadding({ top: 36 })
    .backgroundColor('#D3E5DF')
  }
}
// [End safe_area_expand_adjacent_area]
