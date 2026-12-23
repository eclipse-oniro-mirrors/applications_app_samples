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

// [Start spc_menu_development_guidance_ui_ability_back]
import { hilog } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';

const DOMAIN = 0xF811;
const TAG = '[menuuiabilitydemo_Index]';

@Entry
@Component
struct Index {

  build() {
    RelativeContainer() {
      // [StartExclude spc_menu_development_guidance_ui_ability_back]
      Text($r('app.string.hello_world'))
        .fontSize($r('app.float.page_text_font_size'))
        .fontWeight(FontWeight.Bold)
        .alignRules({
          center: { anchor: '__container__', align: VerticalAlign.Center },
          middle: { anchor: '__container__', align: HorizontalAlign.Center }
        })
      // [EndExclude spc_menu_development_guidance_ui_ability_back]
      Button($r('app.string.back_button_title'))
        .onClick(() => {
          (this.getUIContext().getHostContext() as common.UIAbilityContext).terminateSelf().catch((err: Error) => {
            hilog.error(DOMAIN, TAG, 'error: %{public}s', JSON.stringify(err));
          });
        })
    }
    .height('100%')
    .width('100%')
  }
}
// [End spc_menu_development_guidance_ui_ability_back]