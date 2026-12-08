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

// [Start priorityAndOverflow]
import {
  ToolBarContainer, ToolBarConfigs, DockArea, ToolBarState,
  AdvancedToolBarV2Item, AdvancedToolBarV2Modifier, ToolBarV2StyleConfigs,
  ToolBarV2ItemPlacement, ToolBarV2ItemText, ToolBarV2ItemGroupStyle,
  promptAction, SymbolGlyphModifier, ToolBarV2SymbolGlyph, LengthMetrics
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct PriorityAndOverflow {
  private modifier: AdvancedToolBarV2Modifier = new AdvancedToolBarV2Modifier()
    .mainAxisLength(LengthMetrics.vp(300))
    .crossAxisLength(LengthMetrics.vp(48))
    .style(new ToolBarV2StyleConfigs({
      itemSize: { width: 40, height: 40 }
    }));

  @Local private currentWidth: number = 360;

  @Local private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Favorite' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.heart')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'actions',
    groupStyle: new ToolBarV2ItemGroupStyle({
      placement: ToolBarV2ItemPlacement.MAIN,
      space: LengthMetrics.vp(8),
      stateEffect: true
    }),
    isShowText: false,
    displayPriority: 10,
    action: () => { promptAction.showToast({ message: 'Favorite (Priority 10 · folds last)' }); }
  })
  @Local private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'actions',
    isShowText: false,
    displayPriority: 5,
    action: () => { promptAction.showToast({ message: 'Edit (Priority 5)' }); }
  })
  @Local private item3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Share' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.share')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'actions',
    isShowText: false,
    displayPriority: 1,
    action: () => { promptAction.showToast({ message: 'Share (Priority 1 · folds first)' }); }
  })
  @Local private item4: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'actions',
    isShowText: false,
    displayPriority: 3,
    action: () => { promptAction.showToast({ message: 'Delete (Priority 3)' }); }
  })
  @Local private item5: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Settings' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.gearshape')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'actions',
    isShowText: false,
    displayPriority: 0,
    action: () => { promptAction.showToast({ message: 'Settings (Priority 0 · always collapsed)' }); }
  })
  @Local private item6: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    groupID: 'actions',
    isShowText: false,
    isShowOverflowMenu: true
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          toolBarList: [this.item1, this.item2, this.item3, this.item4, this.item5, this.item6],
          initialParams: { dockArea: DockArea.BOTTOM, state: ToolBarState.FIXED },
          advancedToolBarModifier: this.modifier
        })]
      }) {
        Column({ space: 16 }) {
          Text('Priority and Overflow Menu')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)

          Row({ space: 12 }) {
            Button('Narrow -60vp')
              .fontSize(14)
              .onClick(() => {
                this.currentWidth = Math.max(120, this.currentWidth - 60);
                this.modifier.mainAxisLength(LengthMetrics.vp(this.currentWidth));
              })
            Text(`${this.currentWidth}vp`)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .width(90)
              .textAlign(TextAlign.Center)
            Button('Widen +60vp')
              .fontSize(14)
              .onClick(() => {
                this.currentWidth = Math.min(600, this.currentWidth + 60);
                this.modifier.mainAxisLength(LengthMetrics.vp(this.currentWidth));
              })
          }
          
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
// [End priorityAndOverflow]
