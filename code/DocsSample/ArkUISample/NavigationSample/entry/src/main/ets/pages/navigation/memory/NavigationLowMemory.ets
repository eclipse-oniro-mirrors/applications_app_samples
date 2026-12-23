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
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;

// [Start LowMemory]
@Component
struct DetailPageForLowMemoryTest {
  private pageStack: NavPathStack | undefined = undefined;

  // 页面节点创建时触发：首次入栈时创建，被低内存回收后返回本页面时重新创建
  aboutToAppear(): void {
    hilog.info(DOMAIN, 'testTag', 'DetailPage aboutToAppear');
  }

  // 页面节点销毁时触发：收到低内存信号回收不可见页面节点时打印
  aboutToDisappear(): void {
    hilog.info(DOMAIN, 'testTag', 'DetailPage aboutToDisappear');
  }

  build() {
    NavDestination() {
      Column() {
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
struct RecyclePagesOnLowMemory {
  private pageStack: NavPathStack = new NavPathStack();

  @Builder
  pageMap(name: string) {
    if (name === 'DetailPage') {
      DetailPageForLowMemoryTest()
    }
  }

  build() {
    Navigation(this.pageStack) {
      // 首页内容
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
    .navDestination(this.pageMap)
    // 收到低内存信号时回收不可见页面节点
    .configuration({ recyclePagesOnLowMemory: true })
  }
}
// [End LowMemory]
