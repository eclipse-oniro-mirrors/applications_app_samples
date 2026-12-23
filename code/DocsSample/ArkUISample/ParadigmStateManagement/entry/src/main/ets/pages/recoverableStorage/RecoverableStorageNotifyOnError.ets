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

// [Start recoverable_storage_notify_on_error]
import { RecoverableStorage, RecoverableStorageError } from '@kit.ArkUI';

// 含大字符串属性的类型
class BigDraft {
  public data: string = '';
}

@Entry
@Component
struct BigPage {
  // 回调上报的错误信息，显示在界面上
  @State errorInfo: string = 'notifyOnError: not called yet';
  // 连接可恢复状态变量并注册错误回调
  @State big: BigDraft = RecoverableStorage.connect({
    component: this, // 传入当前组件实例
    type: BigDraft,
    key: 'bigDraft',
    defaultCreator: (): BigDraft => new BigDraft(),
    notifyOnError: (e: RecoverableStorageError) => {
      // 保存或恢复失败时，将上报的原因、受影响的key与附加信息显示在界面上
      this.errorInfo = `notifyOnError: reason=${e.reason}, keys=${e.keys.join(',')}, message=${e.message}`;
    }
  });

  aboutToAppear(): void {
    // 构造超过单实例150KB上限的数据
    this.big.data = 'a'.repeat(200 * 1024);
  }

  aboutToDisappear(): void {
    // 组件销毁时注销可恢复状态变量，注销后不再保存与恢复
    RecoverableStorage.remove(this, 'bigDraft');
  }

  build() {
    Column({ space: 10 }) {
      Text(`data length: ${this.big.data.length}`)
        .fontSize(20)
      Text(this.errorInfo)
        .fontSize(16)
        .fontColor(Color.Red)
        .textAlign(TextAlign.Center)
    }
  }
}

// [End recoverable_storage_notify_on_error]

@Component
export struct RecoverableStorageNotifyOnErrorDecorator {
  @Consume pathStack: NavPathStack;

  build() {
    NavDestination() {
      RecoverableStorageCaseContainer() {
        BigPage()
      }
    }
    .backgroundColor($r('sys.color.comp_background_focus'))
    .title($r('app.string.recoverable_storage_notify_on_error'))
  }
}
