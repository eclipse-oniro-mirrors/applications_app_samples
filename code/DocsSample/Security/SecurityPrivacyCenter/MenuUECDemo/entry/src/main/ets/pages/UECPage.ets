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

// [Start spc_menu_uec_development_guidance_back]
import { UIExtensionContentSession } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0xF811;
const TAG: string = '[menuuecdemo_UECPage]'

@Entry
@Component
struct UECPage {
  private session =
    this.getUIContext().getSharedLocalStorage()?.get<UIExtensionContentSession>('session') as UIExtensionContentSession;

  build() {
    Row() {
      Column() {
        Button($r('app.string.back_button'))
          .onClick(() => {
            try {
              this.session.sendData({ 'action': 'exit' })
            } catch (error) {
              hilog.error(DOMAIN, TAG, 'sendData error');
            }
          })
      }
      .width('100%')
    }
    .height('100%')
  }
}
// [End spc_menu_uec_development_guidance_back]