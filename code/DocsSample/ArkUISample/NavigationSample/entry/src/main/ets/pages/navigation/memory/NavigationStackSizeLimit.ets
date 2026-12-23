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
// [Start StackSizeLimit]
// 全局单例：统计当前存活的NavDestination页面节点数量
class PageInstanceCounter {
  public static readonly instance: PageInstanceCounter = new PageInstanceCounter();
  private static readonly KEY: string = 'pageInstanceCount';

  increase(): void {
    AppStorage.setOrCreate(PageInstanceCounter.KEY,
      (AppStorage.get<number>(PageInstanceCounter.KEY) ?? 0) + 1);
  }

  decrease(): void {
    AppStorage.setOrCreate(PageInstanceCounter.KEY,
      (AppStorage.get<number>(PageInstanceCounter.KEY) ?? 0) - 1);
  }
}

@Component
struct DetailPageForStackSizeTest {
  private pageStack: NavPathStack | undefined = undefined;
  // 与全局单例共享一个计数，计数变化时自动刷新显示
  @StorageLink('pageInstanceCount') instanceCount: number = 0;

  aboutToAppear(): void {
    PageInstanceCounter.instance.increase();
  }

  aboutToDisappear(): void {
    PageInstanceCounter.instance.decrease();
  }

  build() {
    NavDestination() {
      Column({ space: 15 }) {
        Text(`Current stack page instance count: ${this.instanceCount}`)
        // 继续入栈，便于观察超过上限后最早入栈的页面节点被销毁、返回时重新创建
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
    .title('DetailPage')
    .onReady((context: NavDestinationContext) => {
      this.pageStack = context.pathStack;
    })
  }
}

@Entry
@Component
struct NavigationStackSizeLimit {
  private pageStack: NavPathStack = new NavPathStack();
  @StorageLink('pageInstanceCount') instanceCount: number = 0;

  @Builder
  pageMap(name: string) {
    if (name === 'DetailPage') {
      DetailPageForStackSizeTest()
    }
  }

  build() {
    Navigation(this.pageStack) {
      Column({ space: 15 }) {
        Text(`Current page instance count: ${this.instanceCount}`)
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
    .navDestination(this.pageMap)
    // 限制路由栈中最多同时存在3个活跃页面节点，超出的最早入栈页面节点将被销毁
    .configuration({ stackSizeLimit: 3 })
  }
}
// [End StackSizeLimit]
