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

import { ComponentContent } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0xF811;
const TAG = '[Sample_SidebarTabs]';

/**
 * AdaptiveSidebarTabsPage：自适应侧边栏样式页面。
 * 使用 TabBarStyle.SIDEBAR_ADAPTABLE，并通过 barDisplayModeBreakpoint 在不同断点下
 * 切换底部页签与侧边栏布局（sm/md 走底部页签，lg 走侧边栏）。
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

@Entry
@Component
struct AdaptiveSidebarTabsPage {
  build() {
    Column() {
      // [Start sidebar_tabs_title_bar]
      // [Start sidebar_tabs_display_mode_breakpoint]
      // [Start sidebar_tabs_on_display_mode_change]
      Tabs() {
        // [StartExclude sidebar_tabs_title_bar]
        // [StartExclude sidebar_tabs_display_mode_breakpoint]
        // [StartExclude sidebar_tabs_on_display_mode_change]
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
        // [EndExclude sidebar_tabs_title_bar]
        // [EndExclude sidebar_tabs_display_mode_breakpoint]
        // [EndExclude sidebar_tabs_on_display_mode_change]
      }
      .barStyle(TabBarStyle.SIDEBAR_ADAPTABLE)
      // [StartExclude sidebar_tabs_display_mode_breakpoint]
      // [StartExclude sidebar_tabs_on_display_mode_change]
      .sidebarTitleBar({ icon: $r('sys.media.ohos_app_icon'), text: 'TitleBar' })
      // [StartExclude sidebar_tabs_title_bar]
      .sidebarHeader(new ComponentContent(this.getUIContext(), wrapBuilder(sidebarHeaderBuilder)))
      .sidebarFooter(new ComponentContent(this.getUIContext(), wrapBuilder(sidebarFooterBuilder)))
      .sidebarBottomBar(new ComponentContent(this.getUIContext(), wrapBuilder(sidebarBottomBarBuilder)))
      .sidebarSearchable({ placeholder: $r('app.string.search_placeholder') })
      // [EndExclude sidebar_tabs_title_bar]
      .showSidebarControlButton(true)
      // [End sidebar_tabs_title_bar]
      // [EndExclude sidebar_tabs_display_mode_breakpoint]
      .barDisplayModeBreakpoint(
        {
          sm: TabBarDisplayMode.BOTTOM_TABBAR,
          md: TabBarDisplayMode.BOTTOM_TABBAR,
          lg: TabBarDisplayMode.SIDEBAR,
        }
      )
      // [End sidebar_tabs_display_mode_breakpoint]
      // [EndExclude sidebar_tabs_on_display_mode_change]
      .onBarDisplayModeChange((mode: TabBarDisplayMode) => {
        hilog.info(DOMAIN, TAG, 'TabBarDisplayMode change to %{public}s', `${mode}`)
      })
      // [End sidebar_tabs_on_display_mode_change]
    }
  }
}
