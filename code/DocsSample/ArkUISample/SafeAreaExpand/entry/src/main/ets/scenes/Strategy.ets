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
// Strategy.ets
@Entry
@Component
struct Strategy {
  @StorageProp('useImmersiveStrategy') useStrategy: boolean = true;
  private scroller: Scroller = new Scroller();
  private rows: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16];

  aboutToAppear(): void {
    // Set the application's default strategy before the first layout.
    if (this.useStrategy) {
      this.getUIContext().applyDefaultImmersiveStrategy(ImmersiveStrategy.LIST_EXPAND_SAFE_AREA);
    }
  }

  build() {
    Stack() {
      List({ scroller: this.scroller, space: 6 }) {
        ForEach(this.rows, (row: number) => {
          ListItem() {
            Text($r('app.string.trail_number', row))
              .width('100%')
              .height(56)
              .padding({ left: 16 })
              .backgroundColor(row % 2 === 0 ? '#DBF3ED' : '#DDEBFF')
          }
        }, (row: number) => row.toString())
      }
      .width('100%')
      .height('100%')
      .id('strategy-list')
      .onAppear(() => this.scroller.scrollToIndex(3))
    }
    .width('100%')
    .height('100%')
    .safeAreaPadding({ top: 56, bottom: 24 })
    .background('#A5CCEA')
  }
}
// [End safe_area_expand_strategy]
