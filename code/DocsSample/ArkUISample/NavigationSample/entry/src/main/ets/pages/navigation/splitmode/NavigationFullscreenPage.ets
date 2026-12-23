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
// [Start FullscreenPage]
// 分栏模式下从详情页push全屏页示例
// 详情页：显示在右侧内容区，内含进入全屏页的按钮
@Component
struct TestDetailPage {
  private pageStack: NavPathStack = new NavPathStack();

  build() {
    NavDestination() {
      Column({ space: 16 }) {
        Text('DetailPage Content')
          .fontSize(20)
        Button('ViewImage(Fullscreen)')
          .onClick(() => {
            this.pageStack.pushPathByName('ImageViewerPage', null);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('DetailPage')
    .onReady((context: NavDestinationContext) => {
      this.pageStack = context.pathStack;
    })
  }
}

// 全屏页：覆盖整个Navigation（包括导航栏和内容区）
@Component
struct ImageViewerPage {
  private pageStack: NavPathStack | undefined = undefined;

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.TopEnd }) {
        // 请将$r('app.media.startIcon')替换为实际图片资源
        Image($r('app.media.startIcon'))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
        Button('close')
          .margin(16)
          .onClick(() => {
            this.pageStack?.pop();
          })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Black)
    }
    .hideTitleBar(true)
    // 分栏模式下覆盖整个Navigation，全屏显示
    .fullScreenOverlay(true)
    .onReady((context: NavDestinationContext) => {
      this.pageStack = context.pathStack;
    })
  }
}

@Entry
@Component
struct NavigationFullscreenPage {
  private pageStack: NavPathStack = new NavPathStack();

  build() {
    Navigation(this.pageStack) {
      Column() {
        Button('push DetailPage')
          .width('80%')
          .onClick(() => {
            this.pageStack.pushPathByName('DetailPage', null);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('MainPage')
    .mode(NavigationMode.Split)
    // 导航栏宽度占40%
    .navBarWidth('40%')
    .navDestination(this.pageMap)
  }

  @Builder
  pageMap(name: string) {
    if (name === 'DetailPage') {
      TestDetailPage()
    } else if (name === 'ImageViewerPage') {
      ImageViewerPage()
    }
  }
}
// [End FullscreenPage]
