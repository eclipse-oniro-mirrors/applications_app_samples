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

// [Start adaptiveCollapse]
import {
  ToolBarContainer,
  ToolBarConfigs,
  ToolBarContainerConfigs,
  DockArea,
  ToolBarState,
  ToolBarSafeAreaMode,
  AdvancedToolBarV2Item,
  AdvancedToolBarV2Modifier,
  ToolBarV2StyleConfigs,
  ToolBarV2ItemGroupStyle,
  ToolBarV2ItemPlacement,
  ToolBarV2ItemText,
  ToolBarV2TitleConfigs,
  PromptAction,
  SymbolGlyphModifier,
  ToolBarV2SymbolGlyph,
  LengthMetrics,
  ToolBarV2TitleStyle
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct AdaptiveCollapse {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  private topBar = new ToolBarConfigs({
    toolBarList: [
      // 左侧：返回键
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Back' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.chevron_left')) }),
        placement: ToolBarV2ItemPlacement.LEADING,
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Back' });
        }
      }),
      // 左侧：标题（含副标题）
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'File' }),
        placement: ToolBarV2ItemPlacement.LEADING,
        isShowText: false,
        titleConfigs: new ToolBarV2TitleConfigs({
          content: 'File',
          // 副标题
          subTitleContent: 'December 5, 2026',
          // 空间不足时标题压缩至的最小宽度
          style: new ToolBarV2TitleStyle({ minLength: LengthMetrics.vp(100) })
        })
      }),
      // 尾部区域：编辑（独立项）
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Edit' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.ai_edit')) }),
        placement: ToolBarV2ItemPlacement.TRAILING,
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Edit' });
        }
      }),
      // 成组项（组首项，定义groupStyle）
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Font' }),
        icon: new ToolBarV2SymbolGlyph(
          { normal: new SymbolGlyphModifier($r('sys.symbol.doc_text_badge_checkmark_fill')) }),
        // 相同groupID的子项为一组
        groupID: 'edit-group',
        // 分组样式，仅组首项配置生效
        groupStyle: new ToolBarV2ItemGroupStyle({
          space: LengthMetrics.vp(8),
          placement: ToolBarV2ItemPlacement.TRAILING,
          padding: { mainAxisStart: LengthMetrics.vp(4), mainAxisEnd: LengthMetrics.vp(4) },
          // 是否显示分组内子项按压态效果
          stateEffect: false
        }),
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Font' });
        }
      }),
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Options' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.checkmark_circle')) }),
        groupID: 'edit-group',
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Options' });
        }
      }),
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Insert Table' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.grid')) }),
        groupID: 'edit-group',
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Insert Table' });
        }
      }),
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Insert Attachment' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.paperclip')) }),
        groupID: 'edit-group',
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Insert Attachment' });
        }
      }),
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Pencil' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.pencil_tip')) }),
        groupID: 'edit-group',
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Pencil' });
        }
      }),
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Search' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.search_things')) }),
        // 尾随区域独立项，不参与分组
        placement: ToolBarV2ItemPlacement.TRAILING,
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Search' });
        }
      }),
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'Share' }),
        icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.share')) }),
        placement: ToolBarV2ItemPlacement.TRAILING,
        isShowText: false,
        action: () => {
          this.promptAction.showToast({ message: 'Share' });
        }
      }),
      new AdvancedToolBarV2Item({
        content: new ToolBarV2ItemText({ text: 'More' }),
        placement: ToolBarV2ItemPlacement.TRAILING,
        isShowText: false,
        // 溢出菜单按钮，收纳空间不足的子项
        isShowOverflowMenu: true
      })
    ],
    // 停靠顶部，固定态
    initialParams: { dockArea: DockArea.TOP, state: ToolBarState.FIXED },
    advancedToolBarModifier: new AdvancedToolBarV2Modifier()
      // 交叉轴长度
      .crossAxisLength(LengthMetrics.vp(40))
      .style(new ToolBarV2StyleConfigs({
        itemSize: { width: 32, height: 32 },
        stateEffect: false
      }))
  });


  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [this.topBar],
        containerConfigs: new ToolBarContainerConfigs({
          // 顶部PADDING避让，标题区不被内容覆盖
          safeArea: {
            top: ToolBarSafeAreaMode.PADDING,
          }
        }),
      }) {
        Grid() {
          ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9], (item: number) => {
            GridItem() {
              Column() {
                Text(`Image${item}`)
                  .fontSize(14)
                  .borderRadius(8)
              }
              .width('100%')
              .height('100%')
              .justifyContent(FlexAlign.Center)
            }
          })
        }
        .columnsTemplate('1fr 1fr 1fr')
        .rowsTemplate('1fr 1fr 1fr')
        .width('100%')
        .height('100%')
        .padding(8)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FAF8F0')
    .expandSafeArea()

  }
}
// [End adaptiveCollapse]
