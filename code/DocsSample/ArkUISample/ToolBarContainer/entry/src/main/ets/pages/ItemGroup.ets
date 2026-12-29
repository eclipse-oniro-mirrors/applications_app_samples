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
  AdvancedToolBarV2Item,
  AdvancedToolBarV2Modifier,
  ToolBarV2ItemGroupStyle,
  ToolBarV2ItemPlacement,
  ToolBarV2ItemText,
  PromptAction,
  SymbolGlyphModifier,
  ToolBarV2SymbolGlyph,
  LengthMetrics,
  ToolBarV2
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct ItemGroup {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  @Local private searchText: string = '';

  // 第一组：编辑/删除/分享
  // [Start groupStyle]
  @Local private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    // 相同groupID的子项为一组
    groupID: 'edit-group',
    // groupStyle.placement为分组放置位置的默认值，分组内子项的placement不生效
    groupStyle: new ToolBarV2ItemGroupStyle({
      placement: ToolBarV2ItemPlacement.MAIN,
      space: LengthMetrics.vp(8),
      stateEffect: true
    }),
    action: () => {
      this.promptAction.showToast({ message: 'Edit' });
    }
  })
  // [End groupStyle]
  @Local private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    groupID: 'edit-group',
    action: () => {
      this.promptAction.showToast({ message: 'Delete' });
    }
  })
  @Local private item3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Share' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.share')) }),
    groupID: 'edit-group',
    action: () => {
      this.promptAction.showToast({ message: 'Share' });
    }
  })

  // 第二组：自定义TextInput搜索
  @Local private searchItem: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Search' }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'search-group',
    groupStyle: new ToolBarV2ItemGroupStyle({
      placement: ToolBarV2ItemPlacement.MAIN,
      padding: { mainAxisStart: LengthMetrics.vp(4), mainAxisEnd: LengthMetrics.vp(4) },
      stateEffect: false
    }),
    itemSize: { width: 100, height: 56 },
    builder: this.searchInputBuilder
  })

  @Builder
  searchInputBuilder() {
    TextInput({ text: this.searchText, placeholder: 'Search' })
      .width('100%')
      .borderRadius(20)
      .backgroundColor($r('sys.color.comp_background_primary'))
      .onChange((value: string) => {
        this.searchText = value;
      })
  }

  build() {
    Column({space:20}) {
      Text('Standalone toolbar ToolBarV2')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)

      ToolBarV2({
        toolBarList: [this.item1, this.item2, this.item3, this.searchItem],
        advancedToolBarModifier: new AdvancedToolBarV2Modifier()
          .crossAxisLength(LengthMetrics.vp(56))
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#D5D5D5')
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }
}
