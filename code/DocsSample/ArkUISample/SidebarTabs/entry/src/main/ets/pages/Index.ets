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

/**
 * Index：Tabs 侧边栏模式示例入口页。
 * 提供两个按钮，分别跳转到固定侧边栏样式与自适应侧边栏样式两个页面。
 * 按钮均带 .id() 便于 UI 自动化测试按 id 定位。
 */
@Entry
@Component
struct Index {
  build() {
    Column() {
      // 顶部标题条
      Text($r('app.string.index_title'))
        .id('index_title')
        .height('5%')
        .width('100%')
        .textAlign(TextAlign.Center)
        .fontSize(10) // 标题字号
        .fontWeight(FontWeight.Bold)
        .backgroundColor($r('app.color.index_title_background'))
        .fontColor(Color.White)

      Column() {
        Button($r('app.string.button_sidebar_fixed'))
          .id('index_sidebar_tabs_button')
          .width('90%')
          .margin({ top: 20 })
          .onClick(() => {
            this.getUIContext().getRouter().pushUrl({ url: 'pages/SidebarTabsPage' });
          })

        Button($r('app.string.button_sidebar_adaptive'))
          .id('index_adaptive_sidebar_tabs_button')
          .width('90%')
          .margin({ top: 20 })
          .onClick(() => {
            this.getUIContext().getRouter().pushUrl({ url: 'pages/AdaptiveSidebarTabsPage' });
          })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.index_page_background'))
      .justifyContent(FlexAlign.Center)
    }
  }
}
