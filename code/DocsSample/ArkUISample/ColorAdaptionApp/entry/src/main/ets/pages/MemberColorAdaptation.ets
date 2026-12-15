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

// [Start member_color]
import { ConfigurationConstant } from '@kit.AbilityKit';

@Entry
@Component
struct MainPage {
  mode: number = 0;
  @StorageLink('currentColorMode') @Watch('colorModeChange') currentColorMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @State textColor: Resource = $r('app.color.color_light');

  colorModeChange() {
    if (this.mode % 2 === 0) {
      this.textColor = $r('app.color.color_light')
    } else {
      this.textColor = $r('app.color.color_night')
    }
  }

  build() {
    Column() {
      Button('change mode')
        .onClick((event: ClickEvent) => {
          this.mode++
          this.colorModeChange()
        })
      Text('fontColor')
        .fontColor(this.textColor)
    }
  }
}
// [End member_color]
