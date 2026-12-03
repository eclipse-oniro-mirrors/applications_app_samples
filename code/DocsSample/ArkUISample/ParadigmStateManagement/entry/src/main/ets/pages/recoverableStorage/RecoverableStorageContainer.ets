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

// [Start recoverable_storage_container]
import { RecoverableStorage } from '@kit.ArkUI';

// 容器元素类型
class CartItem {
  name: string = '';

  constructor(name: string = '') {
    this.name = name;
  }
}

@Entry
@Component
struct CartPage {
  // 连接容器类可恢复变量，defaultSubCreator使元素恢复为CartItem实例
  @State cart: CartItem[] = RecoverableStorage.connect({
    component: this,   // 传入当前组件实例
    type: Array<CartItem>,
    key: 'cartItems',
    defaultCreator: (): CartItem[] => [new CartItem('item 1')],
    defaultSubCreator: (): CartItem => new CartItem()
  });

  build() {
    Column() {
      // 添加一个容器元素
      Button('add item')
        .onClick(() => {
          this.cart.push(new CartItem(`item ${this.cart.length + 1}`));
        })
      ForEach(this.cart, (item: CartItem) => {
        Text(item.name)
      }, (item: CartItem) => item.name)
    }
  }
}
// [End recoverable_storage_container]

@Component
export struct RecoverableStorageContainerDecorator {
  @Consume pathStack: NavPathStack;

  build() {
    NavDestination() {
      CartPage()
    }
    .backgroundColor('#f1f2f3')
    .title($r('app.string.recoverable_storage_container'))
  }
}
