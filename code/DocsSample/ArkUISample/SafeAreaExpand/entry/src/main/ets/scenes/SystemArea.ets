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

// [Start safe_area_expand_system_area]
// 切换渐变装饰层的上下延伸，观察背景覆盖范围和居中按钮的位置。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
@Entry
@Component
struct SystemArea {
  @State extend: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(LayoutPolicy.matchParent)
        .height(LayoutPolicy.matchParent)
        .linearGradient({ angle: 150, colors: [['#1469AE', 0], ['#74E1C5', 1]] })
        // 省略方向参数时默认选择所有边。本例传入显式空数组关闭布局延伸。
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
          this.extend ? [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM] : [])
      Button(this.extend ? $r('app.string.system_extended') : $r('app.string.system_default'))
        .id('system-toggle')
        .onClick(() => {
          this.extend = !this.extend;
        })
    }
    .width('100%')
    .height('100%')
  }
}
// [End safe_area_expand_system_area]
