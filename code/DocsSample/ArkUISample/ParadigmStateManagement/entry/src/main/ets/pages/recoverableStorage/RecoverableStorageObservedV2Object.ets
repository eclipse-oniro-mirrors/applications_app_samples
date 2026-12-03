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

// [Start recoverable_storage_observed_v2_object]
import { RecoverableStorage, Type } from '@kit.ArkUI';

@ObservedV2
class Attachment {
  @Trace name: string = '';
}

// @ObservedV2装饰的类，嵌套成员使用@Type标注
@ObservedV2
class Envelope {
  @Trace title: string = '';
  @Type(Attachment)
  attach: Attachment = new Attachment();
}

@Entry
@ComponentV2
struct MyPage {
  // 连接可恢复状态变量
  @Local env: Envelope = RecoverableStorage.connect({
    component: this,   // 传入当前组件实例
    type: Envelope,
    key: 'envelope',
    defaultCreator: (): Envelope => new Envelope()
  });

  build() {
    Column() {
      TextInput({ text: this.env.title })
        .onChange((v: string) => {
          this.env.title = v;
        })
    }
  }
}
// [End recoverable_storage_observed_v2_object]

@Component
export struct RecoverableStorageObservedV2ObjectDecorator {
  @Consume pathStack: NavPathStack;

  build() {
    NavDestination() {
      MyPage()
    }
    .backgroundColor('#f1f2f3')
    .title($r('app.string.recoverable_storage_observed_v2_object'))
  }
}
