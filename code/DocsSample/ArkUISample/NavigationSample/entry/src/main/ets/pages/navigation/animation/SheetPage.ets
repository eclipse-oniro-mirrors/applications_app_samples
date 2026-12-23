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

type VoidFunc = () => void;

@Builder
export function SheetPageBuilder() {
  SheetPage();
}

// [Start SheetPage]
@Component
export struct SheetPage {
  private pageStack: NavPathStack = new NavPathStack();
  @State name: string = '';
  // 动画由translateY驱动
  @State translateY: string = '0';

  build() {
    NavDestination() {
      Column({ space: 20 }) {
        Button('push next page')
          .width('80%')
          .height(40)
          .onClick(() => {
            this.pageStack.pushPathByName(
              this.name === 'SheetPageOne' ? 'SheetPageTwo' : 'SheetPageOne', null);
          })
        Button('pop')
          .width('80%')
          .height(40)
          .onClick(() => {
            this.pageStack.pop();
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title(this.name)
    .backgroundColor(this.name === 'SheetPageOne' ? '#FFF1F3F5' : '#FFDDEEFF')
    .translate({ y: this.translateY })
    .onReady((context: NavDestinationContext) => {
      this.name = context.pathInfo.name;
      this.pageStack = context.pathStack;
    })
    .customTransition((operation: NavigationOperation,
      isEnter: boolean): Array<NavDestinationTransition> | undefined => {
      if (operation === NavigationOperation.PUSH && isEnter) {
        // push入场：先移动到屏幕下方（闭包外立即生效），再在event中滑回原位
        this.translateY = '100%';
        const enterEvent: VoidFunc = () => {
          this.translateY = '0';
        };
        return [{
          duration: 400,
          curve: Curve.Friction,
          event: enterEvent,
          onTransitionEnd: () => {
            hilog.info(DOMAIN, 'testTag', `${this.name} push enter transition end`);
          }
        }];
      }
      if (operation === NavigationOperation.POP && !isEnter) {
        // pop出场：在event中滑出到屏幕下方
        const exitEvent: VoidFunc = () => {
          this.translateY = '100%';
        };
        return [{
          duration: 400,
          curve: Curve.Friction,
          event: exitEvent
        }];
      }
      // push出场、pop入场：返回空event保持页面静止，覆盖系统默认的平移缩放动画
      const stayEvent: VoidFunc = () => {
      };
      return [{
        duration: 400,
        event: stayEvent
      }];
    })
  }
}
// [End SheetPage]
