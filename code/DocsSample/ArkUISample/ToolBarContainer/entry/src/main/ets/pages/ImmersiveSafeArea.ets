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

// [Start immersiveSafeArea]
import {
  ToolBarContainer,
  ToolBarConfigs,
  ToolBarContainerConfigs,
  DockArea,
  ToolBarState,
  ToolBarSafeAreaMode,
  AdvancedToolBarV2Item,
  AdvancedToolBarV2Modifier,
  ToolBarV2ItemPlacement,
  ToolBarV2ItemText,
  promptAction,
  SymbolGlyphModifier,
  ToolBarV2SymbolGlyph
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct ImmersiveSafeArea {
  private toolBar = new ToolBarConfigs({
    toolBarList: [
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Share' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.share')) }),
        placement: ToolBarV2ItemPlacement.MAIN,
        groupID: 'toolbar',
        action: () => {
        }
      }),
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Delete' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.delete_left')) }),
        placement: ToolBarV2ItemPlacement.MAIN,
        groupID: 'toolbar',
        action: () => {
        }
      })
    ],
    initialParams: { dockArea: DockArea.BOTTOM }
  });

  private containerConfigs = new ToolBarContainerConfigs({
    safeArea: {
      bottom: ToolBarSafeAreaMode.SAFEAREA_PADDING,
      top: ToolBarSafeAreaMode.SAFEAREA_PADDING,
      left: ToolBarSafeAreaMode.NONE,
      right: ToolBarSafeAreaMode.NONE
    }
  });

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [this.toolBar],
        containerConfigs: this.containerConfigs
      }) {
        Stack({ alignContent: Alignment.TopStart }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('rgb(217, 217, 217)')
            .height(LayoutPolicy.matchParent)
            .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM])

          List() {
            ForEach([1, 2, 3, 4, 5], (item: number) => {
              ListItem() {
                Text(`Content${item}`)
                  .padding(16)
                  .width('100%')
              }
            }, (item: number) => `${item}`)
          }
          .borderWidth(1)
          .width('100%')
          .height('100%')
        }
      }
    }
  }
}
// [End immersiveSafeArea]
