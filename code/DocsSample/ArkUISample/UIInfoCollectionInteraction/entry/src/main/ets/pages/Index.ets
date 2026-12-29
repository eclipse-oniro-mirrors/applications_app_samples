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
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0xF811;
const TAG: string = '[Sample_UIInfoCollectionInteraction]';

@Entry
@Component
struct Index {
  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text($r('app.string.index_title'))
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
        Text($r('app.string.index_intro'))
          .fontSize(14)
          .fontColor(Color.Gray)
        Button($r('app.string.nav_tree'))
          .width('80%')
          .id('navTreeButton')
          .onClick(() => {
            router.pushUrl({ url: 'pages/TreePage' }).catch((err: Error) => {
              hilog.error(DOMAIN, TAG, `cannot push TreePage: ${err.message}`);
            });
          })
        Button($r('app.string.nav_command'))
          .width('80%')
          .id('navCommandButton')
          .onClick(() => {
            router.pushUrl({ url: 'pages/CommandPage' }).catch((err: Error) => {
              hilog.error(DOMAIN, TAG, `cannot push CommandPage: ${err.message}`);
            });
          })
        Button($r('app.string.nav_image'))
          .width('80%')
          .id('navImageButton')
          .onClick(() => {
            router.pushUrl({ url: 'pages/ImagePage' }).catch((err: Error) => {
              hilog.error(DOMAIN, TAG, `cannot push ImagePage: ${err.message}`);
            });
          })
        Button($r('app.string.nav_text'))
          .width('80%')
          .id('navTextButton')
          .onClick(() => {
            router.pushUrl({ url: 'pages/TextPage' }).catch((err: Error) => {
              hilog.error(DOMAIN, TAG, `cannot push TextPage: ${err.message}`);
            });
          })
        Button($r('app.string.nav_gesture'))
          .width('80%')
          .id('navGestureButton')
          .onClick(() => {
            router.pushUrl({ url: 'pages/GesturePage' }).catch((err: Error) => {
              hilog.error(DOMAIN, TAG, `cannot push GesturePage: ${err.message}`);
            });
          })
        Button($r('app.string.nav_change'))
          .width('80%')
          .id('navChangeButton')
          .onClick(() => {
            router.pushUrl({ url: 'pages/ChangeEventPage' }).catch((err: Error) => {
              hilog.error(DOMAIN, TAG, `cannot push ChangeEventPage: ${err.message}`);
            });
          })
        Button($r('app.string.nav_demo'))
          .width('80%')
          .id('navDemoButton')
          .onClick(() => {
            router.pushUrl({ url: 'pages/DemoStartPage' }).catch((err: Error) => {
              hilog.error(DOMAIN, TAG, `cannot push DemoStartPage: ${err.message}`);
            });
          })
      }
      .width('100%')
      .padding(16)
    }
    .height('100%')
    .width('100%')
  }
}
