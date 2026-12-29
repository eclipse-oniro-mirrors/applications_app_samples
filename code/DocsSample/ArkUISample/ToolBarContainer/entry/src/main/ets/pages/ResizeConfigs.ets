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
  AdvancedToolBarV2Item,
  AdvancedToolBarV2Modifier,
  ToolBarV2ItemText,
  ToolBarV2ResizeConfigs,
  ToolBarV2ResizeMode,
  PromptAction,
  SymbolGlyphModifier,
  ToolBarV2SymbolGlyph,
  LengthMetrics
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct ResizeConfigs {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  private modifier: AdvancedToolBarV2Modifier =
    // [Start resizeConfigs]
    new AdvancedToolBarV2Modifier()
      // 主轴长度（水平布局时即宽度）
      .mainAxisLength(LengthMetrics.vp(560))
      // 交叉轴长度（水平布局时即高度）
      .crossAxisLength(LengthMetrics.vp(48))
      // 布局方向
      .direction(Axis.Horizontal)
      // 弹性伸缩：MAIN区域启用伸缩，空间不足时自动压缩
      .resizeConfigs(new ToolBarV2ResizeConfigs({
        main: ToolBarV2ResizeMode.ENABLED
      }));
  // [End resizeConfigs]

  @Local private currentWidth: number = 360;

  @Local private leadingItem: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Back' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.chevron_left')) }),
    groupID: 'edit',
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Back' });
    }
  })
  @Local private mainItem1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    groupID: 'edit',
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Edit' });
    }
  })
  @Local private mainItem2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Search' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.magnifyingglass')) }),
    groupID: 'edit',
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Search' });
    }
  })
  @Local private mainItem3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Favorite' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.heart')) }),
    groupID: 'edit',
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Favorite' });
    }
  })
  @Local private trailingItem: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    groupID: 'edit',
    isShowText: false,
    isShowOverflowMenu: true
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          toolBarList: [this.leadingItem, this.mainItem1, this.mainItem2, this.mainItem3, this.trailingItem],
          initialParams: { dockArea: DockArea.BOTTOM },
          advancedToolBarModifier: this.modifier
        })]
      }) {
        Column({ space: 16 }) {
          Text('Region Elastic Resize Config (resizeConfigs)')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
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
