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
// [Start Placeholder]
import { ComponentContent } from '@kit.ArkUI';

@Builder
function PlaceholderBuilder() {
  Column({ space: 8 }) {
    // 请将$r('app.media.startIcon')替换为实际资源文件
    Image($r('app.media.startIcon'))
      .width(64)
      .height(64)
    Text('push Page from left Side')
      .fontSize(16)
      .fontColor('#99000000')
  }
  .width('100%')
  .height('100%')
  .justifyContent(FlexAlign.Center)
  .backgroundColor('#FFF1F3F5')
}

// 详情页
@Component
struct DetailPage {
  build() {
    NavDestination() {
      Column() {
        Text('DetailPage Content')
          .fontSize(20)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('DetailPage')
  }
}

@Entry
@Component
struct NavigationPlaceholder {
  private pageStack: NavPathStack = new NavPathStack();
  private placeholder: ComponentContent<Object> | undefined = undefined;

  aboutToAppear(): void {
    this.placeholder = new ComponentContent(this.getUIContext(), wrapBuilder(PlaceholderBuilder))
  }

  aboutToDisAppear(): void {
    this.placeholder?.dispose();
    this.placeholder = undefined;
  }

  build() {
    Navigation(this.pageStack) {
      Column() {
        Button('push DetailPage')
          .width('80%')
          .onClick(() => {
            // push后详情页显示在右侧内容区，覆盖默认占位页
            this.pageStack.pushPathByName('DetailPage', null);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('MainPage')
    .mode(NavigationMode.Split)
    .navDestination(this.pageMap)
    .splitPlaceholder(this.placeholder!)
  }

  @Builder
  pageMap(name: string) {
    if (name === 'DetailPage') {
      DetailPage()
    }
  }
}
// [End Placeholder]
