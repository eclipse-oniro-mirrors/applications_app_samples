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

import { RecoverableStorageCaseContainer } from './RecoverableStorageCaseContainer';

// [Start recoverable_storage_plain_object]
import { RecoverableStorage } from '@kit.ArkUI';

// 普通类
class Draft {
  public text: string = '';

  constructor(text: string = '') {
    this.text = text;
  }
}

@Entry
@Component
struct MyPage {
  // 连接可恢复状态变量
  @State draft: Draft = RecoverableStorage.connect({
    component: this, // 传入当前组件实例
    type: Draft,
    key: 'draft',
    defaultCreator: (): Draft => new Draft()
  });

  aboutToDisappear(): void {
    // 组件销毁时注销可恢复状态变量，注销后不再保存与恢复
    RecoverableStorage.remove(this, 'draft');
  }

  build() {
    Column({ space: 10 }) {
      TextInput({ text: this.draft.text })
        .onChange((v: string) => {
          this.draft.text = v;
        })
      // 显示当前草稿内容
      Text(`draft: ${this.draft.text}`)
        .fontSize(20)
    }
  }
}

// [End recoverable_storage_plain_object]

@Component
export struct RecoverableStoragePlainObjectDecorator {
  @Consume pathStack: NavPathStack;

  build() {
    NavDestination() {
      RecoverableStorageCaseContainer() {
        MyPage()
      }
    }
    .backgroundColor($r('sys.color.comp_background_focus'))
    .title($r('app.string.recoverable_storage_plain_object'))
  }
}
