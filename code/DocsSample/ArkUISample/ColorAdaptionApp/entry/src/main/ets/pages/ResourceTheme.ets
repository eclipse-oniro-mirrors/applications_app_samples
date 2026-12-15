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

// [Start resource_theme]
export enum ThemeMode {
  mode1 = 0,
  mode2
}

export class ResourceTheme {
  public themeMode: ThemeMode = ThemeMode.mode1;
  public fontColor: ResourceColor = this.getColor();

  setThemeMode(mode: ThemeMode) {
    this.themeMode = mode
    this.fontColor = this.getColor()
  }
  getThemeMode(): ThemeMode {
    return this.themeMode
  }
  getColor(): ResourceColor {
    if (this.themeMode === ThemeMode.mode1) {
      return $r('app.color.color_light')
    } else {
      return $r('app.color.color_night')
    }
  }
}
// [End resource_theme]
