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
  ToolBarContainer, ToolBarConfigs, DockArea, ToolBarState,
  ToolBarHideMode, ToolBarScrollController,
  AdvancedToolBarV2Item, AdvancedToolBarV2Modifier,
  ToolBarV2ItemPlacement, ToolBarV2ItemText,
  PromptAction, SymbolGlyphModifier, ToolBarV2SymbolGlyph
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct ScrollHide {
  // [Start scrollController]
  // 外部滚动组件的Scroller
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  private scroller: Scroller = new Scroller();
  // 滚动隐藏控制器，SCROLL_UP模式：内容向上滚动时隐藏工具栏
  private scrollController: ToolBarScrollController =
    new ToolBarScrollController(ToolBarHideMode.SCROLL_UP, this.scroller);

  private listItems: string[] = this.buildListItems();

  private buildListItems(): string[] {
    let items: string[] = [];
    for (let i = 1; i <= 40; i++) {
      items.push(`List item ${i}`);
    }
    return items;
  }

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [new ToolBarConfigs({
          // 工具栏子项列表
          toolBarList: [
            new AdvancedToolBarV2Item({
              content: new ToolBarV2ItemText({ text: 'Edit' }),
              icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
              // 相同groupID的子项为一组
              groupID: 'main',
              placement: ToolBarV2ItemPlacement.MAIN,
              action: () => { this.promptAction.showToast({ message: 'Edit' }); }
            }),
            new AdvancedToolBarV2Item({
              content: new ToolBarV2ItemText({ text: 'Delete' }),
              icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
              groupID: 'main',
              placement: ToolBarV2ItemPlacement.MAIN,
              action: () => { this.promptAction.showToast({ message: 'Delete' }); }
            }),
            new AdvancedToolBarV2Item({
              content: new ToolBarV2ItemText({ text: 'Save' }),
              icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.save')) }),
              groupID: 'main',
              placement: ToolBarV2ItemPlacement.MAIN,
              action: () => { this.promptAction.showToast({ message: 'Save' }); }
            })
          ],
          // 停靠底部，固定态
          initialParams: { dockArea: DockArea.BOTTOM, state: ToolBarState.FIXED },
          advancedToolBarModifier: new AdvancedToolBarV2Modifier(),
          // 关联滚动隐藏控制器
          hideController: this.scrollController
          // [End scrollController]
        })]
      }) {
        Column() {
          Text('Scroll Hide (ToolBarScrollController)')
            .fontSize(20).fontWeight(FontWeight.Bold)
            .width('100%').textAlign(TextAlign.Center)
            .margin({ top: 16, bottom: 8 })
          Text('Scroll up to hide toolbar, scroll down to show, force show at edges')
            .fontSize(12).fontColor('#666666')
            .width('100%').textAlign(TextAlign.Center)
            .margin({ bottom: 8 })
          // [Start listScrollCallbacks]
          // 滚动组件使用与控制器相同的Scroller
          Scroll(this.scroller) {
            Column() {
              ForEach(this.listItems, (item: string) => {
                Text(item)
                  .fontSize(14)
                  .padding({ top: 16, bottom: 16, left: 16 })
                  .width('100%')
                  .backgroundColor('#FFFFFF')
                  .borderRadius(8)
                  .margin({ bottom: 8 })
              }, (item: string) => item)
            }
            .padding({ left: 12, right: 12 })
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          // 滚动回调委托给控制器
          .onWillScroll((xOffset: number, yOffset: number, scrollState: ScrollState, scrollSource: ScrollSource) => {
            this.scrollController.onWillScroll(yOffset, scrollState, scrollSource);
          })
          // 滚动停止回调
          .onScrollStop(() => {
            this.scrollController.onScrollStop();
          })
          // 滚动到边缘回调
          .onScrollEdge((edge: Edge) => {
            this.scrollController.onScrollEdge(edge);
          })
          // [End listScrollCallbacks]
        }
        .width('100%').height('100%')
      }
    }
    .width('100%').height('100%').backgroundColor('#D5D5D5')
  }
}
