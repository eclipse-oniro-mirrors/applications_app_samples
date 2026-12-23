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
// [Start ClearStack]
// 详情页：显示主页传入的条目名称
@Component
struct DetailPageForClearStack {
  @State item: string = '';

  build() {
    NavDestination() {
      Column() {
        Text(`content: ${this.item}`)
          .fontSize(20)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('DetailPage')
    .onReady((context: NavDestinationContext) => {
      this.item = context.pathInfo.param as string;
    })
  }
}

@Entry
@Component
struct NavigationClearStack {
  private pageStack: NavPathStack = new NavPathStack();

  build() {
    Navigation(this.pageStack) {
      // 主页（导航栏）：连续点击不同条目，右侧只显示最新详情页
      Column({ space: 12 }) {
        ForEach(['ItemA', 'ItemB', 'ItemC'], (item: string) => {
          Button(item)
            .width('80%')
            .onClick(() => {
              // 从主页侧发起跳转，跳转前系统自动清除上一个详情页
              this.pageStack.pushPathByName('DetailPage', item);
            })
        }, (item: string) => item)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('MainPage')
    .mode(NavigationMode.Split)
    .navDestination(this.pageMap)
    // 开启左起右清栈
    .configuration({ clearContentStackOnPrimaryNavigation: true })
  }

  @Builder
  pageMap(name: string) {
    if (name === 'DetailPage') {
      DetailPageForClearStack()
    }
  }
}
// [End ClearStack]
