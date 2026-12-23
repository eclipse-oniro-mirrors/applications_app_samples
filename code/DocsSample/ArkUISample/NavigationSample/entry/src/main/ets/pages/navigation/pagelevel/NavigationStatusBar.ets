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
// [Start EnableStatusBar]
// 首页：不设置enableStatusBar/enableNavigationIndicator，默认显示状态栏和导航条
@Entry
@Component
struct NavigationStatusBar {
  private pageStack: NavPathStack = new NavPathStack();

  build() {
    Navigation(this.pageStack) {
      Column({ space: 20 }) {
        Text('MainPage')
          .fontSize(20)
        Button('push PhotoPage')
          .onClick(() => {
            this.pageStack.pushPathByName('PhotoPage', null)
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .hideTitleBar(true)
    .navDestination(this.pageMap)
  }

  @Builder
  pageMap(name: string) {
    if (name === 'PhotoPage') {
      PhotoPage()
    }
  }
}

@Component
struct PhotoPage {
  build() {
    NavDestination() {
      // 请将$r('app.media.startIcon')替换为实际图片资源
      Image($r('app.media.startIcon'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Contain)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
    .hideTitleBar(true)
    .enableStatusBar(false, true) // 进入页面隐藏状态栏
    .enableNavigationIndicator(false) // 进入页面隐藏导航条
  }
}
// [End EnableStatusBar]
