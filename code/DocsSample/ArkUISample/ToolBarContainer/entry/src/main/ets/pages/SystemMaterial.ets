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

// [Start systemMaterial]
import {
  ToolBarContainer, ToolBarConfigs, DockArea, ToolBarState,
  AdvancedToolBarV2Item, AdvancedToolBarV2Modifier, ToolBarV2StyleConfigs,
  ToolBarV2ItemPlacement, ToolBarV2ItemText,
  PromptAction, SymbolGlyphModifier, ToolBarV2SymbolGlyph, LengthMetrics,
  uiMaterial
} from '@kit.ArkUI';

@Entry
@ComponentV2
struct SystemMaterial {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  @Local private styleIndex: number = 0;
  private styleNames: string[] = ['ULTRA_THIN', 'THIN', 'REGULAR', 'THICK', 'ULTRA_THICK'];
  // 可切换的系统材质样式
  private immersiveStyles: uiMaterial.ImmersiveStyle[] = [
    uiMaterial.ImmersiveStyle.ULTRA_THIN,
    uiMaterial.ImmersiveStyle.THIN,
    uiMaterial.ImmersiveStyle.REGULAR,
    uiMaterial.ImmersiveStyle.THICK,
    uiMaterial.ImmersiveStyle.ULTRA_THICK,
  ];

  private modifier: AdvancedToolBarV2Modifier = new AdvancedToolBarV2Modifier()
    // 交叉轴长度
    .crossAxisLength(LengthMetrics.vp(56))
    .style(new ToolBarV2StyleConfigs({
      // 系统材质效果，设置后接管背景、边框等视觉属性
      systemBackgroundMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        interactive:true,
        lightEffect:{color:undefined}
      }),
      // 子项尺寸
      itemSize: { width: 48, height: 48 }
    }));

  @Local private item1: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Edit' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.cut')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    // 仅显示图标
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Edit' }); }
  })
  @Local private item2: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Delete' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.trash')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Delete' }); }
  })
  @Local private item3: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'Share' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.share')) }),
    placement: ToolBarV2ItemPlacement.MAIN,
    isShowText: false,
    action: () => { this.promptAction.showToast({ message: 'Share' }); }
  })
  @Local private item4: AdvancedToolBarV2Item = new AdvancedToolBarV2Item({
    content: new ToolBarV2ItemText({ text: 'More' }),
    icon: new ToolBarV2SymbolGlyph({ normal: new SymbolGlyphModifier($r('sys.symbol.more')) }),
    // 尾随区域
    placement: ToolBarV2ItemPlacement.TRAILING,
    isShowText: false,
    // 该子项作为溢出菜单按钮
    isShowOverflowMenu: true
  })

  @Builder
  toolbardemo(){
    ToolBarContainer({
      toolbars: [new ToolBarConfigs({
        // 工具栏子项列表
        toolBarList: [this.item1, this.item2, this.item3, this.item4],
        // 停靠底部，固定态
        initialParams: { dockArea: DockArea.BOTTOM, state: ToolBarState.FIXED },
        // 应用系统材质样式
        advancedToolBarModifier: this.modifier
      })]
    }) {
      Column({ space: 16 }) {
        Text('System Material Toolbar (systemBackgroundMaterial)')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)

        Text(`Current material: ${this.styleNames[this.styleIndex]}`)
          .fontSize(16)
          .fontColor('#333333')

        Column({ space: 8 }) {
          ForEach(this.styleNames, (name: string, index: number) => {
            Button(`${name}`)
              .fontSize(13)
              .width('80%')
              .onClick(() => {
                this.styleIndex = index;
                // 动态切换系统材质
                this.modifier.style(new ToolBarV2StyleConfigs({
                  systemBackgroundMaterial: new uiMaterial.ImmersiveMaterial({
                    style: this.immersiveStyles[index]
                  }),
                  itemSize: { width: 48, height: 48 }
                }));
              })
          }, (name: string, index: number) => `${index}`)
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Center)
    }
  }
  build() {
    Stack() {
      Navigation().title({builder:this.toolbardemo,height:'100%'})
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FAF8F0')
  }
}
// [End systemMaterial]
