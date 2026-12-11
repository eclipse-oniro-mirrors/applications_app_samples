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
import { CustomTransition, PageAnimation } from './CustomNavigationUtils';

@Builder
export function PageOneBuilder() {
  PageOne();
}

// [Start PageOne]
@Component
export struct PageOne {
  private pageStack: NavPathStack = new NavPathStack();
  private pageId: string = '';
  @State translateX: string = '0';

  build() {
    NavDestination() {
      Column() {
        Button('push PageTwo')
          .width('80%')
          .height(40)
          .onClick(() => {
            this.pageStack.pushPathByName('animation-PageTwo', null);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('PageOne')
    .backgroundColor('#FFF1F3F5')
    // 动画由translateX驱动
    .translate({ x: this.translateX })
    .onReady((context: NavDestinationContext) => {
      this.pageStack = context.pathStack;
      if (context.navDestinationId) {
        this.pageId = context.navDestinationId;
        const animation: PageAnimation = {
          setup: (isPush: boolean, isEnter: boolean) => {
            if (isPush) {
              // push：入场页起始于屏幕右侧外，出场页保持原位
              this.translateX = isEnter ? '100%' : '0';
            } else {
              // pop：入场页（下层页）起始于左侧30%偏移处，出场页保持原位
              this.translateX = isEnter ? '-30%' : '0';
            }
          },
          play: (isPush: boolean, isEnter: boolean) => {
            if (isPush) {
              // push：入场页滑动到原位，出场页向左偏移30%
              this.translateX = isEnter ? '0' : '-30%';
            } else {
              // pop：入场页回到原位，出场页滑出屏幕右侧
              this.translateX = isEnter ? '0' : '100%';
            }
          },
          reset: () => {
            this.translateX = '0';
          }
        };
        CustomTransition.getInstance().registerAnimateParam(this.pageId, animation);
      }
    })
    .onDisAppear(() => {
      CustomTransition.getInstance().unRegisterAnimateParam(this.pageId);
    })
  }
}
// [End PageOne]
