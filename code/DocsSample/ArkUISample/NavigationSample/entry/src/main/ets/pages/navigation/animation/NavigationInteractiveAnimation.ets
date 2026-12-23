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

// [Start InteractiveAnimation]
// 页面组件，PageOne与PageTwo复用
@Component
struct InteractivePage {
  private pageStack: NavPathStack = new NavPathStack();
  private pageId: string = '';
  private rectWidth: number = 0;
  @State name: string = '';
  @State translateX: string = '0';

  build() {
    NavDestination() {
      Column({ space: 20 }) {
        Button('push next page')
          .width('80%')
          .height(40)
          .onClick(() => {
            this.pageStack.pushPathByName(this.name === 'PageOne' ? 'PageTwo' : 'PageOne', null);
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
    .backgroundColor(this.name === 'PageOne' ? '#FFF1F3F5' : '#FFDDEEFF')
    .translate({ x: this.translateX })
    .onReady((context: NavDestinationContext) => {
      this.name = context.pathInfo.name;
      this.pageStack = context.pathStack;
      if (context.navDestinationId) {
        this.pageId = context.navDestinationId;
        const animation: PageAnimation = {
          setup: (isPush: boolean, isEnter: boolean) => {
            if (isPush) {
              this.translateX = isEnter ? '100%' : '0';
            } else {
              this.translateX = isEnter ? '-30%' : '0';
            }
          },
          play: (isPush: boolean, isEnter: boolean) => {
            if (isPush) {
              this.translateX = isEnter ? '0' : '-30%';
            } else {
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
    .gesture(PanGesture()
      .onActionStart((event: GestureEvent) => {
        this.rectWidth = event.target.area.width as number;
        // 标记本次转场由手势触发
        CustomTransition.getInstance().interactive = true;
        if (event.offsetX < 0) {
          // 左滑：触发push
          this.pageStack.pushPathByName(this.name === 'PageOne' ? 'PageTwo' : 'PageOne', null);
        } else {
          // 右滑
          this.pageStack.pop();
        }
      })
      .onActionUpdate((event: GestureEvent) => {
        // 根据手指位置计算转场进度并实时更新
        const rate: number = event.fingerList[0].localX / this.rectWidth;
        CustomTransition.getInstance().updateProgress(rate);
      })
      .onActionEnd((event: GestureEvent) => {
        // 超过阈值完成转场，否则取消转场并恢复状态
        const rate: number = event.fingerList[0].localX / this.rectWidth;
        CustomTransition.getInstance().finishInteractiveAnimation(rate);
      })
      .onActionCancel((event: GestureEvent) => {
        // 手势取消时复位标记，避免影响后续按钮触发的转场
        CustomTransition.getInstance().interactive = false;
      })
    )
  }
}

@Entry
@Component
struct InteractiveTransitionDemo {
  private pageStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.pageStack.pushPathByName('PageOne', null);
  }

  @Builder
  PageMap(name: string) {
    InteractivePage()
  }

  build() {
    Navigation(this.pageStack) {
    }
    .hideNavBar(true)
    .navDestination(this.PageMap)
    .customNavContentTransition((from: NavContentInfo, to: NavContentInfo,
      operation: NavigationOperation): NavigationAnimatedTransition | undefined => {
      // 弹窗类型页面与Navigation首页（index为-1）使用系统默认转场
      if (from.mode === NavDestinationMode.DIALOG || to.mode === NavDestinationMode.DIALOG) {
        CustomTransition.getInstance().interactive = false;
        return undefined;
      }
      if (from.index === -1 || to.index === -1) {
        CustomTransition.getInstance().interactive = false;
        return undefined;
      }
      if (!from.navDestinationId || !to.navDestinationId) {
        CustomTransition.getInstance().interactive = false;
        return undefined;
      }
      const fromAnimation: PageAnimation | undefined =
        CustomTransition.getInstance().getAnimateParam(from.navDestinationId);
      const toAnimation: PageAnimation | undefined =
        CustomTransition.getInstance().getAnimateParam(to.navDestinationId);
      if (!fromAnimation || !toAnimation) {
        CustomTransition.getInstance().interactive = false;
        return undefined;
      }
      const isPush: boolean = operation !== NavigationOperation.POP;
      CustomTransition.getInstance().operation = operation;
      if (CustomTransition.getInstance().interactive) {
        // 手势触发，保存proxy，由手势进度驱动，不调用finishTransition
        return {
          isInteractive: true,
          timeout: 2000,
          transition: (proxy: NavigationTransitionProxy) => {
            CustomTransition.getInstance().proxy = proxy;
            fromAnimation.setup(isPush, false);
            toAnimation.setup(isPush, true);
            // 启动到结束状态的动画，手势进度只决定完成还是取消
            this.getUIContext()?.animateTo({ duration: 1000 }, () => {
              fromAnimation.play(isPush, false);
              toAnimation.play(isPush, true);
            });
          },
          onTransitionEnd: (isSuccess: boolean) => {
            CustomTransition.getInstance().proxy = undefined;
            CustomTransition.getInstance().interactive = false;
            if (!isSuccess) {
              // 取消转场后恢复页面到静止状态
              fromAnimation.reset();
              toAnimation.reset();
            }
          }
        };
      }
      // 非手势触发（点击按钮或标题栏返回键）：走普通转场，动画按duration自行播放，结束后调用finishTransition
      return {
        timeout: 2000,
        transition: (proxy: NavigationTransitionProxy) => {
          fromAnimation.setup(isPush, false);
          toAnimation.setup(isPush, true);
          this.getUIContext()?.animateTo({
            duration: 500,
            curve: Curve.EaseInOut,
            onFinish: () => {
              proxy.finishTransition();
            }
          }, () => {
            fromAnimation.play(isPush, false);
            toAnimation.play(isPush, true);
          })
        }
      }
    })
  }
}
// [End InteractiveAnimation]
