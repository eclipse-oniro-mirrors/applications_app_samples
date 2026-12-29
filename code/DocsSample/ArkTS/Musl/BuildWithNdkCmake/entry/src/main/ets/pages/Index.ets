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

import testNapi from 'libentry.so';

@Entry
@Component
struct Index {
  @State message: string = 'BuildWithNdkCmake Demo';
  @State result: string = '';

  build() {
    Row() {
      Column() {
        Text(this.message)
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
        Button('Sum 1 + 100')
          .fontSize(20)
          .margin({ top: 20 })
          .onClick(() => {
            let total = testNapi.sum(1, 100);
            this.result = 'Sum 1 + 100 = ' + total;
          })
        Text(this.result)
          .fontSize(20)
          .margin({ top: 20 })
      }
      .width('100%')
    }
    .height('100%')
  }
}
