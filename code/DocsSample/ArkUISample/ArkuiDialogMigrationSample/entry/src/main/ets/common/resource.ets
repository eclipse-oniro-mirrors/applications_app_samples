/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { UIContext } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;

export class P2PManager {
  public resourceToString(resource: Resource): string {
    const uiContext = UIContext.getCallingScopeUIContext();
    if (!uiContext) {
      return '';
    }
    const hostContext = uiContext.getHostContext();
    if (!hostContext) {
      return '';
    }
    try {
      return hostContext.resourceManager.getStringSync(resource.id);
    } catch (error) {
      hilog.error(DOMAIN, 'testTag', 'Failed to get string. Cause: %{public}s', JSON.stringify(error));
      return '';
    }
  }
}

// 默认导出let
let p2pManager = new P2PManager();

export default p2pManager as P2PManager;