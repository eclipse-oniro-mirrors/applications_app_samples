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

import { router } from '@kit.ArkUI';

// Secondary page used by the content change event demo: pushing and returning
// this page produces PAGE_CHANGE_START and PAGE_CHANGE_END events.
@Entry
@Component
struct ChangeSubPage {
  build() {
    Column({ space: 16 }) {
      Text($r('app.string.change_sub_title'))
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
      Text($r('app.string.change_sub_intro'))
        .fontSize(14)
        .fontColor(Color.Gray)
        .textAlign(TextAlign.Center)
        .padding({ left: 16, right: 16 })
      Button($r('app.string.change_sub_back'))
        .id('changeSubBack')
        .width('60%')
        .onClick(() => {
          router.back();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
