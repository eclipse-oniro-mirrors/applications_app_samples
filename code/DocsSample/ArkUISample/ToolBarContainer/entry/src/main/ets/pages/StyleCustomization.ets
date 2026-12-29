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
  ToolBarV2StyleConfigs,
  ToolBarV2ItemPlacement,
  ToolBarV2ItemText,
  PromptAction,
  SymbolGlyphModifier,
  ToolBarV2SymbolGlyph,
  LengthMetrics
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct StyleCustomization {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  @Local
  private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    action: () => {
      this.promptAction.showToast({ message: 'Edit' });
    }
  })
  @Local
  private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    action: () => {
      this.promptAction.showToast({ message: 'Delete' });
    }
  })
  // [Start separator]
  @Local
  private item3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Share' }),
    icon: new ToolBarV2SymbolGlyph(
      { normal: new SymbolGlyphModifier($r('sys.symbol.arrow_up_left_and_arrow_down_right')) }),
    // 主内容区域
    placement: ToolBarV2ItemPlacement.MAIN,
    // 在该子项后显示分割线
    isShowSeparator: true,
    action: () => {
      this.promptAction.showToast({ message: 'Share' });
    }
  })
  @Local
  private item4: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    // 尾随区域
    placement: ToolBarV2ItemPlacement.TRAILING,
    action: () => {
      this.promptAction.showToast({ message: 'More' });
    }
  })

  // [End separator]

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          toolBarList: [this.item1, this.item2, this.item3, this.item4],
          initialParams: { dockArea: DockArea.BOTTOM, state: ToolBarState.FIXED },
          advancedToolBarModifier: new AdvancedToolBarV2Modifier()
          // [Start stylePadding]
            .style(new ToolBarV2StyleConfigs({
              // 背景模糊
              backgroundBlurStyle: BlurStyle.COMPONENT_THICK,
              // 按压态效果
              stateEffect: true,
              // 分组间距
              groupSpace: LengthMetrics.vp(16),
              // 圆角半径
              borderRadius: LengthMetrics.vp(24),
              // 边框宽度
              borderWidth: LengthMetrics.vp(1),
              // 主轴两端内边距
              padding: { mainAxisStart: LengthMetrics.vp(12), mainAxisEnd: LengthMetrics.vp(12) },
              // 子项文本字号
              fontSize: LengthMetrics.vp(14),
              // 子项尺寸
              itemSize: { width: 48, height: 40 }
            }))
          // [End stylePadding]
        })]
      }) {
        Column() {
          Text('Background blur + borderRadius 24 + border + separator')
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
