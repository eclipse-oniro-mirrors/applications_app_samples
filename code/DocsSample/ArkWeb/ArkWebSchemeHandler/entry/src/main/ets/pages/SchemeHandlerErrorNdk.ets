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
import { webview } from '@kit.ArkWeb';

@Entry
@Component
struct SchemeHandlerErrorNdk {
  myController: webview.WebviewController = new webview.WebviewController('scheme-handler-error');

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Button('DidFailV2')
          .onClick(() => {
            testNapi.setErrorSchemeHandler(0);
            this.myController.loadUrl($r('app.string.example_url'));
          })
        Button('DidFailErrorInfo')
          .onClick(() => {
            testNapi.setErrorSchemeHandler(1);
            this.myController.loadUrl($r('app.string.example_url'));
          })
        Button('ResponseErrorInfo')
          .onClick(() => {
            testNapi.setErrorSchemeHandler(2);
            this.myController.loadUrl($r('app.string.example_url'));
          })
      }

      Web({ src: $r('app.string.example_url'), controller: this.myController })
        .javaScriptAccess(true)
        .onControllerAttached(() => {
          testNapi.setErrorSchemeHandler(0);
        })
        .onErrorReceive((event) => {
          if (event) {
            console.error('getCustomErrorCode:' + event.error.getCustomErrorCode());
            console.error('getErrorCode:' + event.error.getErrorCode());
          }
        })
    }
    .width('100%')
    .height('100%')
  }
}
