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

// [Start recoverable_storage_observed_object]
import { RecoverableStorage } from '@kit.ArkUI';

// @Observed装饰的类
@Observed
class Cart {
  public count: number = 0;
}

@Entry
@Component
struct CartPage {
  // 连接@Observed装饰的对象
  @State cart: Cart = RecoverableStorage.connect({
    component: this, // 传入当前组件实例
    type: Cart,
    key: 'cart',
    defaultCreator: (): Cart => new Cart()
  });

  aboutToDisappear(): void {
    // 组件销毁时注销可恢复状态变量，注销后不再保存与恢复
    RecoverableStorage.remove(this, 'cart');
  }

  build() {
    Column({ space: 10 }) {
      // 点击文本使count加1
      Text(`count: ${this.cart.count}`)
        .fontSize(20)
        .onClick(() => {
          this.cart.count += 1;
        })
    }
  }
}

// [End recoverable_storage_observed_object]

@Component
export struct RecoverableStorageObservedObjectDecorator {
  @Consume pathStack: NavPathStack;

  build() {
    NavDestination() {
      RecoverableStorageCaseContainer() {
        CartPage()
      }
    }
    .backgroundColor($r('sys.color.comp_background_focus'))
    .title($r('app.string.recoverable_storage_observed_object'))
  }
}
