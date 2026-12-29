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

// [Start autoHideReading]
import {
  ToolBarContainer,
  ToolBarConfigs,
  DockArea,
  ToolBarState,
  ToolBarFloatingConfigs,
  ToolBarHideMode,
  ToolBarScrollController,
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
  ColorMetrics
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct AutoHideReading {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  private scroller: Scroller = new Scroller();
  // 滚动隐藏控制器：向上滚动时隐藏工具栏
  private topScrollController: ToolBarScrollController =
    new ToolBarScrollController(ToolBarHideMode.SCROLL_UP, this.scroller);
  // 底部工具栏的滚动隐藏控制器，与顶部共用同一Scroller
  private bottomScrollController: ToolBarScrollController =
    new ToolBarScrollController(ToolBarHideMode.SCROLL_UP, this.scroller);
  private times: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
  private paragraphs: string[] = [
    'This article introduces the definition and goals of "develop once, deploy everywhere" (hereafter referred to as "one-deploy"). It provides end-to-end guidance from the perspectives of experience design, page development, and feature development, helping developers quickly build applications that adapt to multiple types of devices. Before application development, developers should consider the multi-device support scenario as comprehensively as possible to avoid major adjustments to the application architecture when adding new device types later.',
  ];

  @Local
  private topItem1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Back' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.chevron_left')) }),
    // 前导区域
    placement: ToolBarV2ItemPlacement.LEADING,
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Back' });
    }
  })
  @Local
  private topItemTitle: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Memo 1' }),
    placement: ToolBarV2ItemPlacement.LEADING,
    isShowText: false,
    // 标题配置，该子项作为标题载体
    titleConfigs: new ToolBarV2TitleConfigs({
      content: 'Memo 1',
      // 标题所在区域
      placement: ToolBarV2ItemPlacement.LEADING,
      visible: true
    })
  })
  @Local
  private topItem2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Refresh' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.arrow_clockwise')) }),
    // 尾随区域
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Refresh' });
    }
  })
  @Local
  private topItem3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Purchase' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cart')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Purchase' });
    }
  })
  @Local
  private topItem4: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Favorite' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.heart')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Favorite' });
    }
  })
  @Local
  private topItem5: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Bookmark' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.bookmark')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Bookmark' });
    }
  })
  @Local
  private topItem6: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    // 溢出菜单按钮
    isShowOverflowMenu: true
  })

  // 下方工具栏：设置/切换/朗读/目录（一组，组内间距8vp）
  @Local
  private bottomItem1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Settings' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.barrage_setting')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    // 相同groupID的子项为一组
    groupID: 'edit',
    // 分组样式，仅组首项配置生效
    groupStyle: new ToolBarV2ItemGroupStyle({
      // 分组内子项间距
      space: LengthMetrics.vp(8),
      // 是否显示分组内子项按压态效果
      stateEffect: false
    }),
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Settings' });
    }
  })
  @Local
  private bottomItem2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Switch' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.arrow_left_arrow_right')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'edit',
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Switch' });
    }
  })
  @Local
  private bottomItem3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Read Aloud' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.speaker_wave_2_fill')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'edit',
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Read Aloud' });
    }
  })
  @Local
  private bottomItem4: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Catalog' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.list_bullet')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    groupID: 'edit',
    isShowText: false,
    action: () => {
      this.promptAction.showToast({ message: 'Catalog' });
    }
  })

  build() {
    Stack() {
      ToolBarContainer({
        toolbars: [
          // 顶部工具栏：停靠顶部，固定态
          new ToolBarConfigs({
            toolBarList: [this.topItem1, this.topItemTitle, this.topItem2, this.topItem3, this.topItem4, this.topItem5,
              this.topItem6],
            initialParams: { dockArea: DockArea.TOP, state: ToolBarState.FIXED },
            // 禁止拖拽
            floatingConfigs: new ToolBarFloatingConfigs({ draggable: false }),
            advancedToolBarModifier: new AdvancedToolBarV2Modifier()
              // 交叉轴长度
              .crossAxisLength(LengthMetrics.vp(40))
              // 轻量化样式：小尺寸子项、浅色背景加背景模糊
              .style(new ToolBarV2StyleConfigs({
                itemSize: { width: 32, height: 32 },
                stateEffect: false,
                backgroundColor: ColorMetrics.numeric(0xFAF8F0),
                backgroundBlurStyle: BlurStyle.COMPONENT_ULTRA_THIN
              })),
            // 滚动隐藏联动
            hideController: this.topScrollController
          }),
          // 底部工具栏：停靠底部
          new ToolBarConfigs({
            toolBarList: [this.bottomItem1, this.bottomItem2, this.bottomItem3, this.bottomItem4],
            initialParams: { dockArea: DockArea.BOTTOM },
            advancedToolBarModifier: new AdvancedToolBarV2Modifier()
              // 交叉轴长度
              .crossAxisLength(LengthMetrics.vp(40))
              // 轻量化样式：小尺寸子项、浅色背景加背景模糊
              .style(new ToolBarV2StyleConfigs({
                itemSize: { width: 32, height: 32 },
                stateEffect: false,
                backgroundColor: ColorMetrics.numeric(0xFAF8F0),
                backgroundBlurStyle: BlurStyle.COMPONENT_ULTRA_THIN
              })),
            // 滚动隐藏联动
            hideController: this.bottomScrollController
          })
        ],
      }) {
        Scroll(this.scroller) {
          Column() {
            Column()
              .width('100%')
              .height(60)
            ForEach(this.times, (round: number) => {
              ForEach(this.paragraphs, (item: string, index: number) => {
                Text(item)
                  .fontSize(16)
                  .lineHeight(28)
                  .padding({ left: 16, right: 16, bottom: 12 })
                  .width('100%')
              }, (item: string, index: number) => `${index}`)
            }, (round: number) => `round-${round}`)
          }
          .width('100%')
          .padding({ top: 16, bottom: 16 })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Auto)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        // 滚动回调同时委托给顶部和底部控制器
        .onWillScroll((xOffset: number, yOffset: number, scrollState: ScrollState, scrollSource: ScrollSource) => {
          this.topScrollController.onWillScroll(yOffset, scrollState, scrollSource);
          this.bottomScrollController.onWillScroll(yOffset, scrollState, scrollSource);
        })
        .onScrollStop(() => {
          this.topScrollController.onScrollStop();
          this.bottomScrollController.onScrollStop();
        })
        .onScrollEdge((edge: Edge) => {
          this.topScrollController.onScrollEdge(edge);
          this.bottomScrollController.onScrollEdge(edge);
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FAF8F0')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

// [End autoHideReading]
