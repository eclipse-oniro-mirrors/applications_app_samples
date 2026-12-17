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
// [Start sidebar_tabs_page]
import { ComponentContent } from '@kit.ArkUI';

/**
 * SidebarTabsPage：固定侧边栏样式页面。
 * 使用 TabBarStyle.SIDEBAR，并配置 sidebarHeader / sidebarFooter / sidebarBottomBar / sidebarSearchable。
 */
@Builder
function sidebarHeaderBuilder() {
  Column() {
    Text('Header')
  }.width('100%').height(64).justifyContent(FlexAlign.Center)
}

@Builder
function sidebarFooterBuilder() {
  Column() {
    Text('Footer')
  }.width('100%').height(48).justifyContent(FlexAlign.Center)
}

@Builder
function sidebarBottomBarBuilder() {
  Column() {
    Text('BottomBar')
  }.width('100%').height(64).justifyContent(FlexAlign.Center)
}

// [StartExclude sidebar_tabs_page]
@Entry
@Component
struct SidebarTabsPage {
  build() {
    Column() {
// [EndExclude sidebar_tabs_page]
      Tabs() {
        // [StartExclude sidebar_tabs_page]
        TabContent() {
          Column() {
            Text('Page1')
              .width('100%')
              .height('100%')
          }
          .width('100%').height('100%').backgroundColor('#EBF5FF')
        }.tabBar({ text: 'Page1' })

        TabContent() {
          Column() {
            Text('Page2')
              .width('100%')
              .height('100%')
          }
          .width('100%').height('100%').backgroundColor('#EBF5FF')
        }.tabBar({ text: 'Page2' })

        TabContent() {
          Column() {
            Text('Page3')
              .width('100%')
              .height('100%')
          }
          .width('100%').height('100%').backgroundColor('#EBF5FF')
        }.tabBar({ text: 'Page3' })
        // [EndExclude sidebar_tabs_page]
      }
      .barStyle(TabBarStyle.SIDEBAR)
      .sidebarHeader(new ComponentContent(this.getUIContext(), wrapBuilder(sidebarHeaderBuilder)))
      .sidebarFooter(new ComponentContent(this.getUIContext(), wrapBuilder(sidebarFooterBuilder)))
      .sidebarBottomBar(new ComponentContent(this.getUIContext(), wrapBuilder(sidebarBottomBarBuilder)))
      .sidebarSearchable({ placeholder: $r('app.string.search_placeholder') })
      .showSidebarControlButton(true)
// [End sidebar_tabs_page]
    }
  }
}
