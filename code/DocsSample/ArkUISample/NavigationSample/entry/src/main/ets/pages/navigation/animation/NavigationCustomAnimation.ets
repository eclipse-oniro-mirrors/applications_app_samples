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
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;

// [Start CustomAnimation]
@Entry
@Component
struct CustomTransitionDemo {
  private pageStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.pageStack.pushPathByName('animation-PageOne', null);
  }

  build() {
    Navigation(this.pageStack) {
    }
    .hideNavBar(true)
    .title('MainPage')
    .customNavContentTransition((from: NavContentInfo, to: NavContentInfo,
      operation: NavigationOperation): NavigationAnimatedTransition | undefined => {
      // 弹窗类型页面与Navigation首页（index为-1）使用系统默认转场
      if (from.mode === NavDestinationMode.DIALOG || to.mode === NavDestinationMode.DIALOG) {
        return undefined;
      }
      if (from.index === -1 || to.index === -1) {
        return undefined;
      }
      // REPLACE操作按PUSH处理
      const isPush: boolean = operation !== NavigationOperation.POP;
      return {
        // 自定义动画时长500ms，超时时长需大于动画时长
        timeout: 2000,
        onTransitionEnd: (isSuccess: boolean) => {
          hilog.info(DOMAIN, 'testTag', `custom transition end, success: ${isSuccess}`);
        },
        transition: (proxy: NavigationTransitionProxy) => {
          if (!from.navDestinationId || !to.navDestinationId) {
            proxy.finishTransition();
            return;
          }
          const fromAnimation: PageAnimation | undefined =
            CustomTransition.getInstance().getAnimateParam(from.navDestinationId);
          const toAnimation: PageAnimation | undefined =
            CustomTransition.getInstance().getAnimateParam(to.navDestinationId);
          if (!fromAnimation || !toAnimation) {
            proxy.finishTransition();
            return;
          }
          // 1. 在animateTo外设置动画起始状态，立即生效、无动画
          fromAnimation.setup(isPush, false);
          toAnimation.setup(isPush, true);
          // 2. 在animateTo闭包中修改到结束状态，系统自动生成过渡动画
          this.getUIContext()?.animateTo({
            duration: 500,
            curve: Curve.EaseInOut,
            onFinish: () => {
              // 3. 动画结束后必须通知系统转场完成，否则系统会在timeout后强制结束转场
              proxy.finishTransition();
            }
          }, () => {
            fromAnimation.play(isPush, false);
            toAnimation.play(isPush, true);
          });
        }
      }
    })
  }
}
// [End CustomAnimation]
