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
// [Start AnimationUtils]
// 单个页面注册的动画回调
export interface PageAnimation {
  // 设置动画起始状态，在animateTo外调用（无动画立即生效）
  // isPush: 本次转场是否为push (含replace)；isEnter：当前页面是否为入场页
  setup: (isPush: boolean, isEnter: boolean) => void;
  // 设置动画结束状态，必须在animateTo闭包内调用
  play: (isPush: boolean, isEnter: boolean) => void;
  // 取消可交互转场时恢复页面到静止状态
  reset: () => void;
}

const animateParamMap: Map<string, PageAnimation> = new Map();

export class CustomTransition {
  private static instance: CustomTransition = new CustomTransition();

  static getInstance(): CustomTransition {
    return CustomTransition.instance;
  }

  // 页面创建时注册，key为NavDestinationContext中的navDestinationId
  registerAnimateParam(id: string, animation: PageAnimation): void {
    animateParamMap.set(id, animation);
  }

  // 页面销毁时取消注册
  unRegisterAnimateParam(id: string): void {
    animateParamMap.delete(id);
  }

  getAnimateParam(id: string): PageAnimation | undefined{
    return animateParamMap.get(id);
  }

  // 可交互转场：保存transition回调传入的proxy，供手势事件驱动
  proxy: NavigationTransitionProxy | undefined = undefined;
  // 当前转场操作类型，用于换算手势进度
  operation: NavigationOperation = NavigationOperation.PUSH;
  // 本次转场是否由手势触发
  interactive: boolean = false;

  updateProgress(progress: number): void {
    // push时手指进度表示“返回”的程度，pop时表示“完成”的程度
    const rate: number = this.operation === NavigationOperation.PUSH ? 1 - progress : progress;
    this.proxy?.updateTransition?.(rate);
  }

  finishInteractiveAnimation(rate: number): void {
    const isFinish: boolean =
      this.operation === NavigationOperation.PUSH ? rate <= 0.5 : rate > 0.5;
    if (isFinish) {
      this.proxy?.finishTransition();
    } else {
      this.proxy?.cancelTransition?.();
    }
  }
}
// [End AnimationUtils]
