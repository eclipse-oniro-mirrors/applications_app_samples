'use static'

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

import { NavDestination, $r } from '@kit.ArkUI';
// [Start persistence_v2_defaultsubcreator]
import { Entry, ComponentV2, Local, PersistenceV2, Text, Button, ForEach, Column, ColumnOptions,
         StorageDefaultSubCreators } from '@kit.ArkUI';

class Person {
  name: string = 'name';
}

@Entry
@ComponentV2
struct Index {
  @Local people: Array<Person> = PersistenceV2.globalConnect<Array<Person>>({
    type: Class.from<Array<Person>>(),
    key: 'people',
    defaultCreator: () => new Array<Person>(),
    // 设置defaultSubCreators正确恢复Array元素的类型
    defaultSubCreators: new StorageDefaultSubCreators([[Class.from<Person>(), () => new Person()]])
  })!;

  build() {
    Column({ space: 5 } as ColumnOptions) {
      Text(`Array length: ${this.people.length}`)
      // 首先点击按钮添加数据，持久化存储
      Button('Add person')
        .onClick(() => {
          this.people.push(new Person());
          PersistenceV2.save('people');
        })
      // 重新启动应用后，Array元素实际类型被恢复成Person，和参数类型匹配，能正常运行
      ForEach(this.people, (person: Person, index: int) => {
        Text(`People ${person.name} ${index}`)
      })
    }.width('100%')
  }
}
// [End persistence_v2_defaultsubcreator]

@Builder
export function persistenceV2DefaultSubCreator(): void {
  NavDestination() {
    Index();
  }
  .backgroundColor('#f1f2f3')
  .title($r('app.string.persistence_v2_default_subcreator_title'))
}
