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

// [Start resource_theme_adaption]
import { ConfigurationConstant } from '@kit.AbilityKit';
import { ResourceTheme, ThemeMode } from './ResourceTheme';

@Entry
@Component
struct MainPage {
  @StorageLink('currentColorMode') @Watch('colorModeChange') currentColorMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  resourceTheme = new ResourceTheme();
  @State textColor: ResourceColor = this.resourceTheme.getColor();
  @State textContent: string = this.resourceTheme.getThemeMode().toString();

  colorModeChange() {
    if (this.currentColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      this.resourceTheme.setThemeMode(ThemeMode.mode1)
    } else {
      this.resourceTheme.setThemeMode(ThemeMode.mode2)
    }
    this.textContent = this.resourceTheme.getThemeMode().toString()
    this.textColor = this.resourceTheme.getColor()
  }

  build() {
    Column() {
      Text('ThemeMode is ' + this.textContent)
        .fontColor(this.textColor)
    }
  }
}
// [End resource_theme_adaption]
