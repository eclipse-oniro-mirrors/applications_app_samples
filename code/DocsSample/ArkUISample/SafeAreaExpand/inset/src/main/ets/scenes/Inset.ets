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

// [Start safe_area_expand_inset]
// 展开或收起底部操作区，观察操作区占用的高度如何影响Scroll的布局和显示范围。
// 系统应用示例，需使用包含safeAreaInset声明的系统SDK构建。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
@Entry
@Component
struct Inset {
  @State showNote: boolean = false;
  private rows: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18];

  @Builder
  actions() {
    Column({ space: 8 }) {
      Button(this.showNote ? $r('app.string.hide_route_details') : $r('app.string.show_route_details'))
        .id('toggle-details')
        .onClick(() => {
          this.showNote = !this.showNote;
        })
      if (this.showNote) {
        Text($r('app.string.route_distance'))
          .fontColor('#17364A')
      }
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .backgroundColor('#B3DEF3F9')
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 10 }) {
          ForEach(this.rows, (item: number) => {
            Text($r('app.string.trail_number', item))
              .width('100%')
              .height(50)
              .padding({ left: 16 })
              .backgroundColor('#DDEBFF')
          }, (item: number) => item.toString())
        }
        .width('100%')
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .id('inset-scroll')
      .clipContent(ContentClipMode.SAFE_AREA)
    }
    .width('100%')
    .height('100%')
    // 按操作区实际占用的高度动态预留底部避让区域。
    .safeAreaInset({ bottom: { content: () => { this.actions(); } } })
  }
}
// [End safe_area_expand_inset]
