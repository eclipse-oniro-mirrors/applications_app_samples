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
  ToolBarContainer, ToolBarConfigs, ToolBarController, DockArea, ToolBarState,
  ToolBarFloatingConfigs, ToolBarMinimizeConfigs,
  AdvancedToolBarV2Item, AdvancedToolBarV2Modifier,
  ToolBarV2ItemText,
  PromptAction, SymbolGlyphModifier, ToolBarV2SymbolGlyph, LengthMetrics
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct MinimizeFloat {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  private controller = new ToolBarController();

  @Local
  private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    groupID: 'edit',
    action: () => { this.promptAction.showToast({ message: 'Edit' }); }
  })
  @Local
  private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Favorite' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.heart')) }),
    groupID: 'edit',
    action: () => { this.promptAction.showToast({ message: 'Favorite' }); }
  })
  @Local
  private item3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    groupID: 'edit',
    action: () => { this.promptAction.showToast({ message: 'Delete' }); }
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          toolBarList: [this.item1, this.item2, this.item3],
          initialParams: { dockArea: DockArea.BOTTOM, state: ToolBarState.FLOATING },
          advancedToolBarModifier: new AdvancedToolBarV2Modifier(),
          controller: this.controller,
          // [Start minimizeConfigs]
          floatingConfigs: new ToolBarFloatingConfigs({
            // 最小化悬浮球配置
            minimizeConfigs: new ToolBarMinimizeConfigs({
              // 悬浮球图标
              icon: $r('sys.symbol.gearshape'),
              // 悬浮球文本
              text: 'Tool',
              // 悬浮球尺寸
              buoySize: LengthMetrics.vp(56),
              // 图标尺寸
              iconSize: LengthMetrics.vp(24)
            })
          })
          // [End minimizeConfigs]
        })]
      }) {
        Column() {
          // [Start minimizeRestore]
          // 最小化为悬浮球
          Button('minimize()')
            .onClick(() => { this.controller.minimize(); })
            .margin(8)
          // 从悬浮球恢复展开
          Button('restore()')
            .onClick(() => { this.controller.restore(); })
            .margin(8)
          // [End minimizeRestore]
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
