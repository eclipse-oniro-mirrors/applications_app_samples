/*
 * Copyright (c) 2025 Huawei Device Co., Ltd.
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

// [Start observer_comm]
import { UIContext, uiObserver } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';
const DOMAIN = 0xF811;
const TAG = '[Sample_ArkTSRouter]';

export function callbackFunc(info: uiObserver.RouterPageInfo) {
  hilog.info(DOMAIN, TAG, 'RouterPageInfo is : ' + JSON.stringify(info));
}

// 在abilityContext中使用
export function registerRouterPageUpdateWithAbility(context: common.UIAbilityContext): void {
  uiObserver.on('routerPageUpdate', context, callbackFunc);
}

// 在UIContext中使用
export function registerRouterPageUpdateWithUIContext(uiContext: UIContext): void {
  uiObserver.on('routerPageUpdate', uiContext, callbackFunc);
}
// [End observer_comm]
