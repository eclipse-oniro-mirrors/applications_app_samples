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

interface DemoItem {
  name: string;
  router: string;
}

@Entry
@ComponentV2
struct Index {
  private demos: DemoItem[] = [
    { name: '1. Create ToolBarContainer (Basic Usage)', router: 'pages/BasicUsage' },
    { name: '2. Priority and Overflow Menu', router: 'pages/PriorityAndOverflow' },
    { name: '3. Toolbar Group (Grouping)', router: 'pages/ItemGroup' },
    { name: '4. Multi-Toolbar Collaboration', router: 'pages/MultiToolBar' },
    { name: '5. Toolbar Avoidance (PADDING)', router: 'pages/SafeAreaPadding' },
    { name: '6. SAFEAREA_PADDING Immersive', router: 'pages/ImmersiveSafeArea' },
    { name: '7. Handedness Adaptation', router: 'pages/HandednessAdaptation' },
    { name: '8. Floating Pin Toggle', router: 'pages/FloatingAndPin' },
    { name: '9. Dock Snap', router: 'pages/DockSnap' },
    { name: '10. Minimize Float', router: 'pages/MinimizeFloat' },
    { name: '11. Scroll Hide (ToolBarScrollController)', router: 'pages/ScrollHide' },
    { name: '12. Elastic Resize and Region Config', router: 'pages/FlexResize' },
    { name: '13. Style Customization', router: 'pages/StyleCustomization' },
    { name: '14. Title and Subtitle', router: 'pages/TitleAndSubtitle' },
    { name: '15. Overflow Menu Style', router: 'pages/OverflowMenuStyle' },
    { name: '16. Toolbar Auto-Collapse for Immersive Reading', router: 'pages/AutoHideReading' },
    { name: '17. Toolbar Dock Snap for Memo Editing', router: 'pages/MemoEditor' },
    { name: '18. Host Adaptive for Toolbar Item Auto-Collapse', router: 'pages/AdaptiveCollapse' },
    { name: '19. Region Elastic Resize Config (resizeConfigs)', router: 'pages/ResizeConfigs' },
    { name: '20. System Material Toolbar (systemMaterialStyle/systemBackgroundMaterial)', router: 'pages/SystemMaterial' }
  ];

  build() {
    Column() {
      Text('ToolBarContainer Demo')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .padding(16)
        .width('100%')
        .textAlign(TextAlign.Center)

      List({ space: 8 }) {
        ForEach(this.demos, (item: DemoItem, index: number) => {
          ListItem() {
            Text(item.name)
              .fontSize(16)
              .padding(12)
              .width('100%')
              .backgroundColor($r('sys.color.comp_background_secondary'))
              .borderRadius(8)
              .onClick(() => {
                this.getUIContext()
                  .getRouter()
                  .pushUrl({ url: item.router });
              })
          }
        })
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16, bottom: 16 })
    }
    .width('100%')
    .backgroundColor('#D5D5D5')
    .height('100%')
  }
}