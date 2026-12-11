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
// [Start Recoverable]
// 路由参数：各页面在onReady中通过NavPathInfo读取并展示
interface PageParam {
  text: string;
}

@Component
struct PageOne {
  private pageStack: NavPathStack | undefined = undefined;
  @State paramText: string = '';

  build() {
    NavDestination() {
      Column({ space: 15 }) {
        Text(`Page param: ${this.paramText}`)
        Button('push PageTwo')
          .width('80%')
          .onClick(() => {
            let param: PageParam = { text: 'This is PageTwo param' };
            this.pageStack?.pushPathByName('PageTwo', param);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('PageOne')
    .recoverable(true)
    .onReady((context: NavDestinationContext) => {
      this.pageStack = context.pathStack;
      // 通过NavPathInfo获取入栈时传递的参数
      let param = context.pathInfo?.param as PageParam;
      this.paramText = param ? param.text : '';
    })
  }
}

@Component
struct PageTwo {
  private pageStack: NavPathStack | undefined = undefined;
  @State paramText: string = '';

  build() {
    NavDestination() {
      Column({ space: 15 }) {
        Text(`Page param: ${this.paramText}`)
        Button('push PageThree')
          .width('80%')
          .onClick(() => {
            let param: PageParam = { text: 'This is PageThree param' };
            this.pageStack?.pushPathByName('PageThree', param);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('PageTwo')
    .recoverable(true)
    .onReady((context: NavDestinationContext) => {
      this.pageStack = context.pathStack;
      let param = context.pathInfo?.param as PageParam;
      this.paramText = param ? param.text : '';
    })
  }
}

@Component
struct PageThree {
  @State paramText: string = '';

  build() {
    NavDestination() {
      Column({ space: 15 }) {
        Text(`Page param: ${this.paramText}`)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('PageThree')
    .recoverable(true)
    .onReady((context: NavDestinationContext) => {
      let param = context.pathInfo?.param as PageParam;
      this.paramText = param ? param.text : '';
    })
  }
}

@Entry
@Component
struct NavigationRecoverable {
  private pageStack: NavPathStack = new NavPathStack();

  @Builder
  pageMap(name: string) {
    if (name === 'PageOne') {
      PageOne()
    } else if (name === 'PageTwo') {
      PageTwo()
    } else if (name === 'PageThree') {
      PageThree()
    }
  }

  build() {
    Navigation(this.pageStack) {
      Column({ space: 15 }) {
        Button('push PageOne')
          .width('80%')
          .onClick(() => {
            let param: PageParam = { text: 'This is PageOne param' };
            this.pageStack.pushPathByName('PageOne', param);
          })
        Button('push PageTwo')
          .width('80%')
          .onClick(() => {
            let param: PageParam = { text: 'This is PageTwo param' };
            this.pageStack.pushPathByName('PageTwo', param);
          })
        Button('push PageThree')
          .width('80%')
          .onClick(() => {
            let param: PageParam = { text: 'This is PageThree param' };
            this.pageStack.pushPathByName('PageThree', param);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('MainPage')
    .navDestination(this.pageMap)
    .id('mainNavigation') // recoverable生效的前提
    .recoverable(true)
  }
}
// [End Recoverable]
