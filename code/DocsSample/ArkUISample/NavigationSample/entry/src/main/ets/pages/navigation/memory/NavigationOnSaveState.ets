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
// [Start OnSaveState]
// 路由参数：携带页面层级
interface DetailPageParam {
  level: number;
}

@Component
struct DetailPageForSaveState {
  private pageStack: NavPathStack | undefined = undefined;
  private scroller: Scroller = new Scroller();
  private items: number[] = [];
  private level: number = 1;
  private needRestoreScroll: boolean = false;
  @State inputText: string = '';
  @State scrollOffset: number = 0;

  aboutToAppear(): void {
    // 页面节点被创建（首次进入或销毁后重建）时触发
    this.getUIContext().getPromptAction().showToast({ message: `DetailPage${this.level} aboutToAppear` });
    for (let i = 0; i < 100; i++) {
      this.items.push(i);
    }
  }

  aboutToDisappear(): void {
    // 页面节点被销毁（超出stackSizeLimit或低内存回收）时触发
    this.getUIContext().getPromptAction().showToast({ message: `DetailPage${this.level} aboutToDisappear` });
  }

  build() {
    NavDestination() {
      Column({ space: 15 }) {
        TextInput({ placeholder: 'Input(for OnSaveState Test)', text: this.inputText })
          .width('90%')
          .onChange((value: string) => {
            this.inputText = value;
          })
        List({ scroller: this.scroller }) {
          ForEach(this.items, (item: number) => {
            ListItem() {
              Text(`ListItem ${item}`)
                .width('100%')
                .height(72)
                .textAlign(TextAlign.Center)
                .backgroundColor('#FFF1F3F5')
            }
          }, (item: number) => item.toString())
        }
        .width('90%')
        .layoutWeight(1)
        .onDidScroll(() => {
          this.scrollOffset = this.scroller.currentOffset().yOffset;
        })
        Button(`push DetailPage${this.level + 1}`)
          .width('90%')
          .onClick(() => {
            let param: DetailPageParam = { level: this.level + 1 };
            this.pageStack?.pushPathByName('DetailPage', param);
          })
      }
      .width('100%')
      .height('100%')
      .padding({ top: 16 })
    }
    .title(`DetailPage${this.level}`)
    .onReady((context: NavDestinationContext) => {
      this.pageStack = context.pathStack;
    })
    // 页面隐藏后触发，保存自定义状态。状态对象必须可序列化
    .onSaveState(() => {
      let state: Record<string, Object> = {
        'inputText': this.inputText,
        'scrollOffset': this.scrollOffset
      };
      return state;
    })
    // 页面重建时触发，恢复自定义状态
    .onRestoreState((savedState: Record<string, Object> | null) => {
      if (savedState) {
        this.inputText = savedState['inputText'] as string;
        this.scrollOffset = savedState['scrollOffset'] as number;
        // 此时NavDestination内部的组件尚未创建完成，不建议直接操作组件，仅记录待恢复标记
        this.needRestoreScroll = true;
      }
    })
    // 页面即将显示时触发，此时列表组件已创建，消费恢复标记并恢复滚动位置
    .onWillShow(() => {
      if (this.needRestoreScroll) {
        this.scroller.scrollTo({ xOffset: 0, yOffset: this.scrollOffset });
        this.needRestoreScroll = false;
      }
    })
  }
}

@Entry
@Component
struct NavigationOnSaveState {
  private pageStack: NavPathStack = new NavPathStack();

  @Builder
  pageMap(name: string, param: Object) {
    if (name === 'DetailPage') {
      DetailPageForSaveState({ level: (param as DetailPageParam).level })
    }
  }

  build() {
    Navigation(this.pageStack) {
      Column({ space: 15 }) {
        Button('push DetailPage1')
          .width('80%')
          .onClick(() => {
            let param: DetailPageParam = { level: 1 };
            this.pageStack.pushPathByName('DetailPage', param);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('MainPage')
    .navDestination(this.pageMap)
    // 最多同时存在2个活跃节点，入栈第3个详情页时最早入栈的详情页被销毁
    .configuration({ stackSizeLimit: 2, recyclePagesOnLowMemory: true })
  }
}
// [End OnSaveState]
