/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { SubtitleStyleModel } from '../model/SubtitleStyleModel';

@Component
export struct SubtitleSettingsPanel {
  @ObjectLink style: SubtitleStyleModel;
  @State private delayInvalid: boolean = false;


  // 部分系统版本的下拉框不会自动显示选中项，需要同时设置value。
  private sizeOptions(): SelectOption[] {
    return [
      { value: $r('app.string.playback_subtitle_style_small') },
      { value: $r('app.string.playback_subtitle_style_medium') },
      { value: $r('app.string.playback_subtitle_style_large') }
    ];
  }

  private colorOptions(): SelectOption[] {
    return [
      { value: $r('app.string.subtitle_white') },
      { value: $r('app.string.subtitle_yellow') },
      { value: $r('app.string.subtitle_cyan') }
    ];
  }

  private backgroundOptions(): SelectOption[] {
    return [
      { value: $r('app.string.subtitle_transparent') },
      { value: $r('app.string.subtitle_translucent') },
      { value: $r('app.string.subtitle_dark') }
    ];
  }

  private positionOptions(): SelectOption[] {
    return [
      { value: $r('app.string.subtitle_bottom') },
      { value: $r('app.string.subtitle_top') }
    ];
  }
  build() {
    Scroll() {
      Column({ space: 16 }) {
        Text($r('app.string.subtitle_delay_ms')).width('100%')
        TextInput({ text: this.style.delayInput }).maxLength(8)
          .onChange((text: string): void => { this.style.delayInput = text; this.delayInvalid = false; })
        Button($r('app.string.subtitle_delay_apply'))
          .onClick((): void => { this.delayInvalid = !this.style.applyDelay(); })
        if (this.delayInvalid) { Text($r('app.string.subtitle_delay_invalid')).fontColor('#C93535') }
        Row() {
          Text($r('app.string.subtitle_visible')).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.style.visible })
            .accessibilityText($r('app.string.subtitle_visible'))
            .onChange((value: boolean) => this.style.visible = value)
        }.width('100%')
        Text($r('app.string.subtitle_size')).width('100%')
        Select(this.sizeOptions()).selected(this.style.sizeIndex)
          .value(this.sizeOptions()[this.style.sizeIndex].value)
          .onSelect((index: number) => this.style.sizeIndex = index)
          .width('100%')
        Text($r('app.string.subtitle_color')).width('100%')
        Select(this.colorOptions()).selected(this.style.colorIndex)
          .value(this.colorOptions()[this.style.colorIndex].value)
          .onSelect((index: number) => this.style.colorIndex = index)
          .width('100%')
        Text($r('app.string.subtitle_background')).width('100%')
        Select(this.backgroundOptions()).selected(this.style.backgroundIndex)
          .value(this.backgroundOptions()[this.style.backgroundIndex].value)
          .onSelect((index: number) => this.style.backgroundIndex = index)
          .width('100%')
        Text($r('app.string.subtitle_position')).width('100%')
        Select(this.positionOptions()).selected(this.style.positionIndex)
          .value(this.positionOptions()[this.style.positionIndex].value)
          .onSelect((index: number) => this.style.positionIndex = index)
          .width('100%')
        Text($r('app.string.subtitle_preview'))
          .fontSize(this.style.fontSize())
          .fontColor(this.style.fontColor())
          .backgroundColor(this.style.backgroundColor())
          .textShadow({ radius: 2, color: '#FF000000', offsetX: 1, offsetY: 1 })
          .padding(12)
        Button($r('app.string.subtitle_reset')).onClick((): void => { this.style.reset(); this.delayInvalid = false; })
      }.width('100%').padding(20)
    }.scrollBar(BarState.Auto)
  }
}
