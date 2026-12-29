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

// [Start safe_area_expand_strategy]
// 让三列List使用应用默认裁剪策略，重启后对比它们在上下避让区域中的显示效果。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
import { LengthMetrics } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

@Entry
@Component
struct Strategy {
  @StorageProp('useImmersiveStrategy') useStrategy: boolean = false;
  @State restarting: boolean = false;
  private columns: number[] = [0, 1, 2];
  private scrollers: Scroller[] = [new Scroller(), new Scroller(), new Scroller()];
  private colors: string[] = ['#B9DED4', '#C8DBF4', '#EADBC3'];
  private rows: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20];

  aboutToAppear(): void {
    // 在应用首次布局前设置默认策略。单个List显式设置具体的clipContent时，以该组件的设置为准。
    if (this.useStrategy) {
      this.getUIContext().applyDefaultImmersiveStrategy(ImmersiveStrategy.LIST_EXPAND_SAFE_AREA);
    }
  }

  private restartWithStrategy(): void {
    const context = this.getUIContext().getHostContext();
    if (!context) {
      return;
    }
    this.restarting = true;
    try {
      // 默认策略只在首次布局前生效。重启并将下一次启动的模式交给StrategyAbility。
      context.getApplicationContext().restartApp({
        abilityName: 'StrategyAbility',
        parameters: { strategy: this.useStrategy ? 'off' : 'on' }
      });
    } catch (error) {
      this.restarting = false;
      hilog.error(0xF811, '[Sample_SafeAreaExpand]', 'Unable to restart: %{public}s', (error as Error).message);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.strategy_restart_failed') });
    }
  }

  @Builder
  routeList(column: number) {
    List({ scroller: this.scrollers[column], space: 4 }) {
      ForEach(this.rows, (row: number) => {
        ListItem() {
          Text($r('app.string.trail_number', column * this.rows.length + row))
            .width('100%')
            .height(55)
            .textAlign(TextAlign.Center)
            .fontColor('#173D45')
            .backgroundColor(row % 2 === 0 ? this.colors[column] : '#F7FAF9')
        }
      }, (row: number) => row.toString())
    }
    .layoutWeight(1)
    .height('100%')
    .id(`strategy-list-${column}`)
    .scrollBar(BarState.Off)
    .onAppear(() => this.scrollers[column].scrollToIndex(4, false, ScrollAlign.START, {
      extraOffset: LengthMetrics.vp(37)
    }))
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Stack() {
        Row({ space: 6 }) {
          ForEach(this.columns, (column: number) => {
            this.routeList(column)
          }, (column: number) => column.toString())
        }
        .width('100%')
        .height('100%')
        .padding({ left: 8, right: 8 })
      }
      .width('100%')
      .height('100%')
      .safeAreaPadding({ top: 64, bottom: 32 })

      Button(this.useStrategy ? $r('app.string.strategy_restart_off') : $r('app.string.strategy_restart_on'))
        .id('strategy-toggle')
        .height(36)
        .constraintSize({ minWidth: 208 })
        .margin({ top: 8 })
        .backgroundColor('#256B64')
        .enabled(!this.restarting)
        .onClick(() => this.restartWithStrategy())
    }
    .width('100%')
    .height('100%')
    .background('#E8F0F2')
  }
}
// [End safe_area_expand_strategy]
