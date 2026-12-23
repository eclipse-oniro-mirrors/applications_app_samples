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
// [Start HomeDestination]
// 主页NavDestination：作为Navigation的导航栏内容
@Component
struct Homepage {
  private pageStack: NavPathStack | undefined = undefined;

  build() {
    NavDestination() {
      Column({ space: 12 }) {
        Button('push DetailPage')
          .width('80%')
          .onClick(() => {
            this.pageStack?.pushPathByName('DetailPage', null);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('HomePage')
    .hideBackButton(true)
    .onReady((context: NavDestinationContext) => {
      this.pageStack = context.pathStack;
    })
  }
}

// 详情页：显示在右侧内容区
@Component
struct MyDetailPage {
  build() {
    NavDestination() {
      Text('Detail Content')
        .fontSize(20)
    }
    .title('DetailPage')
  }
}

@Entry
@Component
struct NavigationHomeDestination {
  private pageStack: NavPathStack = new NavPathStack();

  build() {
    // 第二个参数指定主页NavDestination的名称
    Navigation(this.pageStack, { name: 'HomePage' }) {
    }
    .mode(NavigationMode.Split)
    // 导航栏宽度等属性控制主页NavDestination的布局
    .navBarWidth('40%')
    .navDestination(this.pageMap)
  }

  @Builder
  pageMap(name: string) {
    if (name === 'HomePage') {
      Homepage()
    } else if (name === 'DetailPage') {
      MyDetailPage()
    }
  }
}
// [End HomeDestination]
