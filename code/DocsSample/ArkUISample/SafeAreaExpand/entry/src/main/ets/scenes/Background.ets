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

// [Start safe_area_expand_background]
// 在同一页面切换纯色和图片背景，观察上下边缘的覆盖范围和前景按钮的位置。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
// 图片资源$r('app.media.coast')位于resources/base/media/coast.svg，单独编译请复制或替换为本地图片。
@Entry
@Component
struct Background {
  @State usePicture: boolean = false;

  @Builder
  artwork() {
    Column() {
      Image($r('app.media.coast'))
        .syncLoad(true)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  foreground() {
    Button(this.usePicture ? $r('app.string.background_picture') : $r('app.string.background_color'))
      .id('background-toggle')
      .onClick(() => {
        this.usePicture = !this.usePicture;
      })
  }

  build() {
    Stack() {
      if (this.usePicture) {
        Stack() {
          this.foreground()
        }
        .width('100%')
        .height('100%')
        // 明确指定自定义背景要延伸的边，前景继续按Stack的原有布局定位。
        .background(this.artwork(),
          { ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM] })
      } else {
        Stack() {
          this.foreground()
        }
        .width('100%')
        .height('100%')
        .background('#166A80')
      }
    }
    .width('100%')
    .height('100%')
  }
}
// [End safe_area_expand_background]
