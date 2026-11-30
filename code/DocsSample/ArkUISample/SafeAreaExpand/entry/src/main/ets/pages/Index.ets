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

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

interface SamplePage {
  path: string;
  title: ResourceStr;
}

@Entry
@Component
struct Index {
  private scenes: SamplePage[] = [
    { path: 'scenes/Background', title: $r('app.string.scene_background') },
    { path: 'scenes/VideoArea', title: $r('app.string.scene_video_area') },
    { path: 'scenes/SystemArea', title: $r('app.string.scene_system_area') },
    { path: 'scenes/AdjacentArea', title: $r('app.string.scene_adjacent_area') },
    { path: 'scenes/NavigationBars', title: $r('app.string.scene_navigation_bars') },
    { path: 'scenes/TabsArea', title: $r('app.string.scene_tabs_area') },
    { path: 'scenes/CustomTabs', title: $r('app.string.scene_custom_tabs') },
    { path: 'scenes/Rolling', title: $r('app.string.scene_rolling') },
    { path: 'scenes/DynamicBar', title: $r('app.string.scene_dynamic_bar') },
    { path: 'scenes/Columns', title: $r('app.string.scene_columns') },
    { path: 'scenes/Rotation', title: $r('app.string.scene_rotation') }
  ];

  build() {
    List({ space: 8 }) {
      ForEach(this.scenes, (scene: SamplePage) => {
        ListItem() {
          Button(scene.title)
            .id(scene.path)
            .width('100%')
            .onClick(() => {
              this.getUIContext().getRouter().pushUrl({ url: scene.path });
            })
        }
      }, (scene: SamplePage) => scene.path)
      ListItem() {
        Button($r('app.string.strategy_title'))
          .id('strategy-launch')
          .width('100%')
          .onClick(() => {
            const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
            if (!context) {
              return;
            }
            context.startAbility({
              bundleName: context.abilityInfo.bundleName,
              abilityName: 'StrategyAbility'
            }).catch((error: Error) => {
              hilog.error(0xF811, '[Sample_SafeAreaExpand]', 'Unable to open strategy: %{public}s', error.message);
            });
          })
      }
    }
    .id('scene-list')
    .width('100%')
    .height('100%')
    .padding(16)
  }
}
