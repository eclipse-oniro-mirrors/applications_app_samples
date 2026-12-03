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

// [Start recoverable_storage_observed_object]
import { RecoverableStorage } from '@kit.ArkUI';

// @Observed装饰的类
@Observed
class Cart {
  count: number = 0;
}

@Entry
@Component
struct CartPage {
  // 连接@Observed装饰的对象
  @State cart: Cart = RecoverableStorage.connect({
    component: this,   // 传入当前组件实例
    type: Cart,
    key: 'cart',
    defaultCreator: (): Cart => new Cart()
  });

  build() {
    Column() {
      Text(`count: ${this.cart.count}`)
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
      CartPage()
    }
    .backgroundColor('#f1f2f3')
    .title($r('app.string.recoverable_storage_observed_object'))
  }
}
