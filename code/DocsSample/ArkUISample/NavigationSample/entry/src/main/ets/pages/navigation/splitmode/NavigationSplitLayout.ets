/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the 'License');
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an 'AS IS' BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
// [Start SplitLayout]
@Entry
@Component
struct SplitLayoutDemo {
  private pageStack: NavPathStack = new NavPathStack();

  build() {
    Navigation(this.pageStack) {
      // 导航栏内容
      Column({ space: 12 }) {
        Text('NavBar')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Button('push DetailPage')
          .onClick(() => {
            this.pageStack.pushPath({ name: 'DetailPage' });
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('SplitLayout')
    // 按宽度与高宽比自适应：宽度足够且高宽比合适时分栏，否则回落为单栏
    .mode(NavigationMode.AUTO_WITH_ASPECT_RATIO)
    // 导航栏宽度范围：Navigation宽度的40%~60%
    .navBarWidthRange(['40%', '60%'])
    // 内容区最小宽度360vp，与navBarWidthRange共同约束导航栏与内容区的宽度边界
    .minContentWidth(360)
    // 显示分割线拖拽条
    .enableDragBar(true)
    // 自定义分割线样式：颜色、分割线上下两端与导航栏顶/底端的边距
    .divider({ color: Color.Black, startMargin: 24, endMargin: 24 })
    .navDestination(this.pageMap)
    .width('100%')
    .height('100%')
  }

  // 页面映射：根据路由名称加载对应的NavDestination子页
  @Builder
  pageMap(name: string) {
    if (name === 'DetailPage') {
      DetailPage()
    }
  }
}

@Component
struct DetailPage {
  build() {
    NavDestination() {
      Column() {
        Text('DetailPage')
          .fontSize(20)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('DetailPage')
  }
}
// [End SplitLayout]
