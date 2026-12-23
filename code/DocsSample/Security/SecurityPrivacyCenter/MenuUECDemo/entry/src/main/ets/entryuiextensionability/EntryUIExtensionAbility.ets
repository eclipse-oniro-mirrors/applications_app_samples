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

// [Start spc_menu_uec_development_guidance_ability]
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UIExtensionAbility, UIExtensionContentSession, Want } from '@kit.AbilityKit';

const DOMAIN = 0xF811;
const TAG: string = '[menuuecdemo_EntryUIExtensionAbility]';

export default class EntryUIExtensionAbility extends UIExtensionAbility {
  onSessionCreate(want: Want, session: UIExtensionContentSession) {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onSessionCreate');
    let param: Record<string, Object> = {
      'session': session
    }
    let storage: LocalStorage = new LocalStorage(param)
    session.loadContent('pages/UECPage', storage)
  }
  // [StartExclude spc_menu_uec_development_guidance_ability]
  async onCreate(): Promise<void> {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onCreate');
  }

  onSessionDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onSessionDestroy');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onDestroy');
  }
  // [EndExclude spc_menu_uec_development_guidance_ability]
}
// [End spc_menu_uec_development_guidance_ability]