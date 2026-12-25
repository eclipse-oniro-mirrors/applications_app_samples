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

// [Start multiToolBar]
import {
  ToolBarContainer,
  ToolBarConfigs,
  ToolBarContainerConfigs,
  DockArea,
  ToolBarSafeAreaMode,
  AdvancedToolBarV2Item,
  ToolBarV2ItemPlacement,
  ToolBarV2ItemText,
  PromptAction,
  SymbolGlyphModifier,
  ToolBarV2SymbolGlyph,
  LengthMetrics,
  ToolBarV2ItemImage
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct MultiToolBar {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  @Local
  private topItem1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Copy' }),
    icon: new ToolBarV2ItemImage({ src: $r('sys.media.ohos_ic_public_copy') }),
    // 仅显示图标
    isShowText: false,
    // 相同groupID的子项为一组
    groupID: 'edit',
    action: () => {
      this.promptAction.showToast({ message: 'Copy' });
    }
  })
  @Local
  private topItem2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Cut' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    isShowText: false,
    groupID: 'edit',
    action: () => {
      this.promptAction.showToast({ message: 'Cut' });
    }
  })

  @Local
  private topItem3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    // 尾随区域独立项，不参与分组
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'More' });
    }
  })
  @Local
  private bottomItem1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Favorite' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.heart')) }),
    // 相同groupID的子项为一组
    groupID: 'edit-group',
    action: () => {
      this.promptAction.showToast({ message: 'Fav' });
    }
  })
  @Local
  private bottomItem2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Share' }),
    icon: new ToolBarV2SymbolGlyph(
      { normal: new SymbolGlyphModifier($r('sys.symbol.arrow_up_left_and_arrow_down_right')) }),
    groupID: 'edit-group',
    action: () => {
      this.promptAction.showToast({ message: 'Share' });
    }
  })
  @Local
  private bottomItem3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    // 尾随区域独立项，不参与分组
    placement: ToolBarV2ItemPlacement.TRAILING,
    action: () => {
      this.promptAction.showToast({ message: 'Delete' });
    }
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [
          // 右侧工具栏
          new ToolBarConfigs({
            // 工具栏子项列表
            toolBarList: [this.topItem1, this.topItem2, this.topItem3],
            // 停靠右侧
            initialParams: { dockArea: DockArea.RIGHT },
          }),
          // 底部工具栏
          new ToolBarConfigs({
            toolBarList: [this.bottomItem1, this.bottomItem2, this.bottomItem3],
            // 停靠底部
            initialParams: { dockArea: DockArea.BOTTOM },
          })
        ],
        // 容器级配置
        // [Start gutter]
        containerConfigs: new ToolBarContainerConfigs({
          // 多工具栏之间的间距
          gutter: LengthMetrics.vp(16),
          // 各边停靠偏移
          dockOffset: {
            top: LengthMetrics.vp(16),
            bottom: LengthMetrics.vp(16),
            left: LengthMetrics.vp(12),
            right: LengthMetrics.vp(12)
          },
          // 逐边避让策略
          safeArea: { top: ToolBarSafeAreaMode.PADDING, bottom: ToolBarSafeAreaMode.PADDING }
        })
        // [End gutter]
      }) {
        Column() {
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
// [End multiToolBar]
