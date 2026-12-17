/*
 * Copyright (c) 2025 Huawei Device Co., Ltd.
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

// [Start text_color]
import { ConfigurationConstant } from '@kit.AbilityKit';

@Entry
@Component
struct MainPage {
  @StorageLink('currentColorMode') @Watch('colorModeChange') currentColorMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @State textColor: Resource = $r('app.color.color_light');

  colorModeChange() {
    if (this.currentColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      this.textColor = $r('app.color.color_light')
    } else {
      this.textColor = $r('app.color.color_night')
    }
  }

  build() {
    Column() {
      Text('fontColor')
        .fontColor(this.textColor)
    }
  }
}
// [End text_color]
