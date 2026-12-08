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

import {
  ToolBarContainer,
  ToolBarConfigs,
  DockArea,
  ToolBarState,
  AdvancedToolBarV2Item,
  AdvancedToolBarV2Modifier,
  ToolBarV2ItemPlacement,
  ToolBarV2ItemText,
  ToolBarV2TitleConfigs,
  ToolBarV2TitleStyle,
  promptAction,
  SymbolGlyphModifier,
  ToolBarV2SymbolGlyph,
  LengthMetrics,
  ToolBarV2StyleConfigs
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct TitleAndSubtitle {
  @Local
  private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Back' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.chevron_left')) }),
    placement: ToolBarV2ItemPlacement.LEADING,
    isShowText: false,
    action: () => {
      promptAction.showToast({ message: 'Back' });
    }
  })
  // [Start titleConfigs]
  @Local
  private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Title' }),
    placement: ToolBarV2ItemPlacement.MAIN,
    titleConfigs: new ToolBarV2TitleConfigs({
      content: 'Main Title',
      subTitleContent: 'Subtitle content',
      placement: ToolBarV2ItemPlacement.LEADING,
      visible: true,
      style: new ToolBarV2TitleStyle({
        fontSize: LengthMetrics.vp(18),
        fontWeight: FontWeight.Bold,
        minLength: LengthMetrics.vp(48)
      }),
      subTitleStyle: new ToolBarV2TitleStyle({
        fontSize: LengthMetrics.vp(10),
        fontWeight: FontWeight.Regular
      })
    })
  })
  // [End titleConfigs]
  @Local
  private item3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => {
      promptAction.showToast({ message: 'More' });
    }
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          toolBarList: [this.item1, this.item2, this.item3],
          initialParams: { dockArea: DockArea.TOP, state: ToolBarState.FIXED },
          advancedToolBarModifier: new AdvancedToolBarV2Modifier().crossAxisLength(LengthMetrics.vp(40))
            .style(new ToolBarV2StyleConfigs({ itemSize: { width: 32, height: 32 } }))
        })]
      }) {
        Column() {
          Text('Main Title 18fp Bold + Subtitle 10fp Regular')
            .fontSize(16)
        }
        .width('100%')
        .height('100%')
        .alignItems(HorizontalAlign.Center)
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#D5D5D5')
  }
}
