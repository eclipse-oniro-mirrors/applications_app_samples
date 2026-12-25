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
  ToolBarContainer, ToolBarConfigs, ToolBarContainerConfigs, DockArea, ToolBarState,
  ToolBarFloatingConfigs, HandednessAdaptationMode,
  AdvancedToolBarV2Item, AdvancedToolBarV2Modifier,
  ToolBarV2ItemText,
  PromptAction, SymbolGlyphModifier, ToolBarV2SymbolGlyph
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct HandednessAdaptation {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  @Local
  private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    groupID: 'edit',
    action: () => { this.promptAction.showToast({ message: 'Edit' }); }
  })
  @Local
  private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    groupID: 'edit',
    action: () => { this.promptAction.showToast({ message: 'Delete' }); }
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          toolBarList: [this.item1, this.item2],
          initialParams: { dockArea: DockArea.BOTTOM, state: ToolBarState.FLOATING },
          advancedToolBarModifier: new AdvancedToolBarV2Modifier(),
          floatingConfigs: new ToolBarFloatingConfigs({
            dockAreas: [DockArea.BOTTOM, DockArea.LEFT, DockArea.RIGHT]
          })
        })],
        // [Start adaptToHandedness]
        containerConfigs: new ToolBarContainerConfigs({
          // 启用操作跟手，根据操作手自动调整停靠位置
          adaptToHandedness: HandednessAdaptationMode.DEFAULT
        })
        // [End adaptToHandedness]
      }) {
        Column() {
          Text('Handedness Adaptation (Requires container width > 600vp)')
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
