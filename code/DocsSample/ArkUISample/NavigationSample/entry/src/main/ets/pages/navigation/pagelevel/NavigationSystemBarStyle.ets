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
// [Start SystemBarStyle]
import { window } from '@kit.ArkUI';

// 统一控制面板：包含跳转浅色、深色页面的按钮，有首页、浅色页、深色页共同引用
// 通过queryNavigationInfo获取所属Navigation的路由栈，无需各页面传入
@Component
struct ControlPanel {
  private stack: NavPathStack | undefined = undefined;

  aboutToAppear(): void {
    let info = this.queryNavigationInfo();
    this.stack = info?.pathStack;
  }

  build() {
    Column({ space: 12 }) {
      Button('push LightPage')
        .onClick(() => {
          this.stack?.pushPathByName('LightPage', null)
        })
      Button('push DarkPage')
        .onClick(() => {
          this.stack?.pushPathByName('DarkPage', null)
        })
    }
    .justifyContent(FlexAlign.Center)
  }
}

// 首页：浅色背景，状态栏内容使用深色
@Entry
@Component
struct NavigationSystemBarStyleDemo {
  private pageStack: NavPathStack = new NavPathStack();
  private homeBarStyle: window.SystemBarStyle = { statusBarContentColor: '#000000' };

  build() {
    Navigation(this.pageStack) {
      Column({ space: 20 }) {
        Text('MainPage')
          .fontSize(20)
        ControlPanel()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .hideTitleBar(true)
    // 背景设置在Navigation上，整个页面区域均应用该背景色
    .backgroundColor('#FFF5F5F5')
    .systemBarStyle(this.homeBarStyle)
    .navDestination(this.pageMap)
  }

  @Builder
  pageMap(name: string) {
    if (name === 'LightPage') {
      LightPage()
    } else if (name === 'DarkPage') {
      DarkPage()
    }
  }
}

// 浅色页面：浅色背景，状态栏内容使用深色
@Component
struct LightPage {
  private lightBarStyle: window.SystemBarStyle = { statusBarContentColor: '#000000' };

  build() {
    NavDestination() {
      Column({ space: 20 }) {
        Text('LightPage')
          .fontSize(20)
        ControlPanel()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .hideTitleBar(true)
    // 背景设置在NavDestination上，整个页面区域均应用该背景色
    .backgroundColor('#FFE8E8E8')
    .systemBarStyle(this.lightBarStyle)
  }
}

// 深色页面：深色背景，状态栏内容使用浅色
@Component
struct DarkPage {
  private darkBarStyle: window.SystemBarStyle = { statusBarContentColor: '#FFFFFF' };

  build() {
    NavDestination() {
      Column({ space: 20 }) {
        Text('DarkPage')
          .fontSize(20)
          .fontColor(Color.White)
        ControlPanel()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .hideTitleBar(true)
    // 背景设置在NavDestination上，整个页面区域均应用该背景色
    .backgroundColor('#FF1A1A1A')
    .systemBarStyle(this.darkBarStyle)
  }
}
// [End SystemBarStyle]
