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
  ToolBarV2ItemState, AdvancedToolBarV2Item, AdvancedToolBarV2Modifier,
  ToolBarV2ItemPlacement, ToolBarV2ItemText,
  promptAction, SymbolGlyphModifier, ToolBarV2SymbolGlyph
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct FloatingAndPin {
  @Local private callbackLog: string = 'Callback log will appear here';
  // [Start pinUnpin]
  private controller = new ToolBarController();

  private togglePin(): void {
    if (this.controller.getState() === ToolBarState.FLOATING) {
      this.controller.pin();
      this.item1.state = ToolBarV2ItemState.ACTIVATE;
    } else {
      this.controller.unpin();
      this.item1.state = ToolBarV2ItemState.ENABLE;
    }
  }
  // [End pinUnpin]

  @Local
  private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Pin' }),
    icon: new ToolBarV2SymbolGlyph({
      normal: new SymbolGlyphModifier($r('sys.symbol.pin')),
      activated: new SymbolGlyphModifier($r('sys.symbol.pin_fill')),
    }),
    state: ToolBarV2ItemState.ENABLE,
    groupID: 'edit-group',
    action: () => { this.togglePin(); }
  })
  @Local
  private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    groupID: 'edit-group',
    action: () => { promptAction.showToast({ message: 'Edit' }); }
  })
  @Local
  private item3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    groupID: 'edit-group',
    action: () => { promptAction.showToast({ message: 'Delete' }); }
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          toolBarList: [this.item1, this.item2, this.item3],
          initialParams: { dockArea: DockArea.BOTTOM, state: ToolBarState.FLOATING },
          advancedToolBarModifier: new AdvancedToolBarV2Modifier(),
          controller: this.controller,
          // [Start callbacks]
          callbacks: {
            onDock: (area: DockArea, direction: Axis) => {
              this.callbackLog = `onDock: area=${area}, direction=${direction}`;
            },
            onDragStart: () => {
              this.callbackLog = 'onDragStart: Drag started';
            },
            onDrag: (x: number, y: number) => {
              this.callbackLog = `onDrag: x=${Math.round(x)}, y=${Math.round(y)}`;
            },
            onDragEnd: () => {
              this.callbackLog = 'onDragEnd: Drag ended';
            },
            onStateChange: (state: ToolBarState) => {
              this.callbackLog = `onStateChange: ${state}`;
            }
          }
          // [End callbacks]
        })]
      }) {
        Column({ space: 12 }) {
          Text('Floating pin toggle + callback listening')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)

          Row({ space: 8 }) {
            Button('setDock(LEFT)')
              .onClick(() => { this.controller.setDock(DockArea.LEFT); })
            Button('setDock(BOTTOM)')
              .onClick(() => { this.controller.setDock(DockArea.BOTTOM); })
          }

          Text(this.callbackLog)
            .fontSize(13)
            .fontColor('#333333')
            .padding(8)
            .backgroundColor('#FFFFFF')
            .borderRadius(8)
            .width('80%')
            .textAlign(TextAlign.Center)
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
