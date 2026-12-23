/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the 'License');
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an 'AS IS' BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
// [Start BarStyle]
// 公用列表内容：clipMode支持配置Scroll的裁剪模式，用于SAFE_AREA_PADDING子页
@Component
struct OrangeList {
  clipMode: ContentClipMode = ContentClipMode.BOUNDARY;
  private arr: Array<number> = [];

  aboutToAppear(): void {
    for (let i = 0; i < 30; ++i) {
      this.arr.push(i);
    }
  }

  build() {
    Scroll() {
      Column({ space: 10 }) {
        ForEach(this.arr, (item: number) => {
          Stack() {
            Text(`${item}`)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
          }
          .width('95%')
          .height(80)
          .borderRadius(10)
          .backgroundColor(Color.Orange)
        }, (item: number) => `${item}`)
      }
    }
    .width('100%')
    .height('100%')
    .clipContent(this.clipMode)
  }
}

// BarStyle.SAFE_AREA_PADDING：内容区渲染延伸到标题栏下
@Component
struct SafeAreaPaddingTitlePage {
  build() {
    NavDestination() {
      // 按安全区裁剪内容：列表项滚动时可渲染到标题栏之下
      OrangeList({ clipMode: ContentClipMode.SAFE_AREA })
    }
    .title('SAFE_AREA_PADDING', {
      backgroundColor: '#55EEb44f',
      backgroundBlurStyle: BlurStyle.BACKGROUND_THIN,
      barStyle: BarStyle.SAFE_AREA_PADDING
    })
  }
}

@Entry
@Component
struct NavigationBarStyle {
  private pageStack: NavPathStack = new NavPathStack();

  build() {
    Navigation(this.pageStack) {
      Column({ space: 12 }) {
        Button('SAFE_AREA_PADDING')
          .width('80%')
          .onClick(() => {
            this.pageStack.pushPathByName('SafeAreaPaddingTitlePage', null);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('barStyle')
    .navDestination(this.pageMap)
    .width('100%')
    .height('100%')
  }

  @Builder
  pageMap(name: string) {
    if (name === 'SafeAreaPaddingTitlePage') {
      SafeAreaPaddingTitlePage()
    }
  }
}
// [End BarStyle]
