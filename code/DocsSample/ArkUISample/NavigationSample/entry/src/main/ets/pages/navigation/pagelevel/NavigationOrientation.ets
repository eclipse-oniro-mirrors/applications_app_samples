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
// [Start Orientation]
import { window } from '@kit.ArkUI';

// 跳转面板：首页与四个方向页面公用，用于在不同方向的页面之间跳转
@Component
struct OrientationPanel {
  private stack: NavPathStack | undefined = undefined;

  aboutToAppear(): void {
    let info = this.queryNavigationInfo();
    this.stack = info?.pathStack;
  }

  build() {
    Column({ space: 12 }) {
      Button('push Portrait')
        .width('80%')
        .onClick(() => {
          this.stack?.pushPathByName('PortraitPage', null)
        })
      Button('push Landscape')
        .width('80%')
        .onClick(() => {
          this.stack?.pushPathByName('LandscapePage', null);
        })
      Button('push PortraitInverted')
        .width('80%')
        .onClick(() => {
          this.stack?.pushPathByName('PortraitInvertedPage', null);
        })
      Button('push LandscapeInverted')
        .width('80%')
        .onClick(() => {
          this.stack?.pushPathByName('LandscapeInvertedPage', null);
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}

// 方向页面：进入页面后窗口自动旋转到指定方向，退出后自动恢复上一页面的方向
@Component
struct OrientationPage {
  pageTitle: string = '';
  orientation: window.Orientation = window.Orientation.PORTRAIT;
  bgColor: ResourceColor = Color.White;

  build() {
    NavDestination() {
      OrientationPanel()
    }
    .title(this.pageTitle)
    .preferredOrientation(this.orientation)
    .backgroundColor(this.bgColor)
  }
}

@Entry
@Component
struct NavigationOrientation {
  private pageStack: NavPathStack = new NavPathStack();

  build() {
    Navigation(this.pageStack) {
      OrientationPanel()
    }
    .title('MainPage')
    .navDestination(this.pageMap)
    // 显示指定单栏模式，防止窗口旋转到横屏/反向横屏后Auto模式切换为分栏布局
    .mode(NavigationMode.Stack)
    .width('100%')
    .height('100%')
  }

  @Builder
  pageMap(name: string) {
    if (name === 'PortraitPage') {
      // 竖屏
      OrientationPage({ pageTitle: 'Portrait', orientation: window.Orientation.PORTRAIT, bgColor: Color.White })
    } else if (name === 'LandscapePage') {
      // 横屏
      OrientationPage({ pageTitle: 'Landscape', orientation: window.Orientation.LANDSCAPE, bgColor: '#fff6fcf5' })
    } else if (name === 'PortraitInvertedPage') {
      // 反向竖屏
      OrientationPage({
        pageTitle: 'PortraitInverted',
        orientation: window.Orientation.PORTRAIT_INVERTED,
        bgColor: '#fffffbf0'
      })
    } else if (name === 'LandscapeInvertedPage') {
      // 反向横屏
      OrientationPage({
        pageTitle: 'LandscapeInverted',
        orientation: window.Orientation.LANDSCAPE_INVERTED,
        bgColor: '#fff7f7f7'
      })
    }
  }
}
// [End Orientation]
