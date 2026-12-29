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

// [Start memoEditor]
import {
  ToolBarContainer, ToolBarConfigs, ToolBarContainerConfigs, DockArea, ToolBarState,
  ToolBarSafeAreaMode,
  AdvancedToolBarV2Item, AdvancedToolBarV2Modifier, ToolBarV2StyleConfigs, ToolBarV2ItemGroupStyle,
  ToolBarV2ItemPlacement, ToolBarV2ItemText,
  PromptAction, SymbolGlyphModifier, ToolBarV2SymbolGlyph, LengthMetrics, ToolBarFloatingConfigs
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct MemoEditor {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  // 上方工具栏：返回(leading) + 收藏/分享/删除/溢出菜单(trailing)
  @Local private topItem1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Back' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.chevron_left')) }),
    placement: ToolBarV2ItemPlacement.LEADING,
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Back' }); }
  })
  @Local private topItem2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Favorite' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.heart')) }),
    // 尾随区域
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Favorite' }); }
  })
  @Local private topItem3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Share' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.share')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Share' }); }
  })
  @Local private topItem4: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Delete' }); }
  })
  @Local private topItem5: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    // 溢出菜单按钮
    isShowOverflowMenu: true
  })

  // 下方工具栏：编辑/插入图片/插入附件/插入表格/画笔（一组，组内间距8vp）
  @Local private bottomItem1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.ai_edit')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    // 相同groupID的子项为一组
    groupID: 'edit',
    groupStyle: new ToolBarV2ItemGroupStyle({
      space: LengthMetrics.vp(8),
      stateEffect: false
    }),
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Edit' }); }
  })
  @Local private bottomItem2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Insert Image' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.picture')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'edit',
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Insert Image' }); }
  })
  @Local private bottomItem3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Insert Attachment' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.folder')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'edit',
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Insert Attachment' }); }
  })
  @Local private bottomItem4: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Insert Table' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.grid')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'edit',
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Insert Table' }); }
  })
  @Local private bottomItem5: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Pencil' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.pencil_tip')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'edit',
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Pencil' }); }
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [
          // 顶部工具栏：停靠顶部，固定态，禁止拖拽
          new ToolBarConfigs({
            toolBarList: [this.topItem1, this.topItem2, this.topItem3, this.topItem4, this.topItem5],
            initialParams: { dockArea: DockArea.TOP, state: ToolBarState.FIXED },
            // 禁止拖拽
            floatingConfigs: new ToolBarFloatingConfigs({ draggable: false }),
            advancedToolBarModifier: new AdvancedToolBarV2Modifier()
              .crossAxisLength(LengthMetrics.vp(40))
              .style(new ToolBarV2StyleConfigs({
                itemSize: { width: 32, height: 32 },
                stateEffect: false
              }))
          }),
          // 底部工具栏：停靠底部
          new ToolBarConfigs({
            toolBarList: [this.bottomItem1, this.bottomItem2, this.bottomItem3, this.bottomItem4, this.bottomItem5],
            initialParams: { dockArea: DockArea.BOTTOM },
            advancedToolBarModifier: new AdvancedToolBarV2Modifier()
              // 交叉轴长度
              .crossAxisLength(LengthMetrics.vp(40))
              // 子项尺寸样式
              .style(new ToolBarV2StyleConfigs({
                itemSize: { width: 32, height: 32 },
                stateEffect: false
              }))
          })
        ],
        // 容器级配置
        containerConfigs: new ToolBarContainerConfigs({
          // 顶部PADDING避让，编辑区避开工具栏
          safeArea: {
            top: ToolBarSafeAreaMode.PADDING,
          }
        })
      }) {
        Stack() {
          Column() {
            TextArea({ text: 'Enter memo content here...' })
              .width('100%')
              .layoutWeight(1)
              .fontSize(18)
              .padding(16)
              .backgroundColor('#FAF8F0')
          }
          .width('100%')
          .height('100%')
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FAF8F0')
    .expandSafeArea()

  }
}
// [End memoEditor]
