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
  PromptAction,
  SymbolGlyphModifier,
  ToolBarV2SymbolGlyph,
  LengthMetrics
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct FlexResize {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  @Local
  private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Back' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.chevron_left')) }),
    placement: ToolBarV2ItemPlacement.LEADING,
    action: () => {
      this.promptAction.showToast({ message: 'Back' });
    }
  })
  @Local
  private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Search' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.magnifyingglass')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    action: () => {
      this.promptAction.showToast({ message: 'Search' });
    }
  })
  @Local
  private item3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    action: () => {
      this.promptAction.showToast({ message: 'Edit' });
    }
  })
  @Local
  private item4: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    action: () => {
      this.promptAction.showToast({ message: 'More' });
    }
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          toolBarList: [this.item1, this.item2, this.item3, this.item4],
          initialParams: { dockArea: DockArea.BOTTOM, state: ToolBarState.FIXED },
          // [Start elasticModifier]
          advancedToolBarModifier: new AdvancedToolBarV2Modifier()
            // 主轴长度（水平布局时即宽度）
            .mainAxisLength(LengthMetrics.vp(320))
            // 交叉轴长度（水平布局时即高度）
            .crossAxisLength(LengthMetrics.vp(48))
            // 布局方向
            .direction(Axis.Horizontal)
          // [End elasticModifier]
        })]
      }) {
        Column() {
          Text('mainAxisLength=320')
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
