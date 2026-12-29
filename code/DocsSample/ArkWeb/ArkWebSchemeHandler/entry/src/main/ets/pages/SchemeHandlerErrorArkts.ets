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

import { webview, WebNetErrorList } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';

@Entry
@Component
struct SchemeHandlerErrorArkts {
  controller: webview.WebviewController = new webview.WebviewController();
  schemeHandler: webview.WebSchemeHandler = new webview.WebSchemeHandler();

  private setupDidFailV2(): void {
    // [Start did_fail_v2_arkts]
    this.schemeHandler.onRequestStart((request: webview.WebSchemeHandlerRequest,
      resourceHandler: webview.WebResourceHandler) => {
      // 直接调用didFail(WebNetErrorList.ERR_CONNECTION_FAILED, true)，自动构造一个网络请求错误ERR_CONNECTION_FAILED。
      resourceHandler.didFail(WebNetErrorList.ERR_CONNECTION_FAILED, true);
      return true;
    })
    // [End did_fail_v2_arkts]
  }

  private setupResponseCustomErrorCode(): void {
    // [Start set_custom_error_code_arkts]
    this.schemeHandler.onRequestStart((request: webview.WebSchemeHandlerRequest,
      resourceHandler: webview.WebResourceHandler) => {
      let response = new webview.WebSchemeHandlerResponse();
      try {
        // 为Response设置自定义错误码，Web内核不解析该错误码，仅通过onErrorReceive事件透传给应用。
        response.setCustomErrorCode(1001);
        // 获取当前Response的自定义错误码。
        console.info('[schemeHandler] getCustomErrorCode:' + response.getCustomErrorCode());

        // 将携带自定义错误码的Response传递给Web内核。
        resourceHandler.didReceiveResponse(response);

        // 使用网络错误码结束当前请求，Web内核触发onErrorReceive事件时将自定义错误码透传给应用。
        resourceHandler.didFail(WebNetErrorList.ERR_FAILED);
      } catch (error) {
        console.error(`[schemeHandler] ErrorCode: ${(error as BusinessError).code}, Message: ${(error as BusinessError).message}`);
      }
      return true;
    })
    // [End set_custom_error_code_arkts]
  }

  private setupDidFailWithCustomErrorCode(): void {
    // [Start did_fail_with_custom_error_code_arkts]
    this.schemeHandler.onRequestStart((request: webview.WebSchemeHandlerRequest,
      resourceHandler: webview.WebResourceHandler) => {
      // 直接调用didFail结束请求，并携带自定义错误码1001。
      resourceHandler.didFail(WebNetErrorList.ERR_FAILED, true, 1001);
      return true;
    })
    // [End did_fail_with_custom_error_code_arkts]
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Button('didFailV2')
          .onClick(() => {
            this.setupDidFailV2();
            this.controller.loadUrl($r('app.string.example_url'));
          })
        Button('setCustomErrorCode')
          .onClick(() => {
            this.setupResponseCustomErrorCode();
            this.controller.loadUrl($r('app.string.example_url'));
          })
        Button('didFailCustomCode')
          .onClick(() => {
            this.setupDidFailWithCustomErrorCode();
            this.controller.loadUrl($r('app.string.example_url'));
          })
      }

      // [Start on_error_receive_custom_error_code]
      Web({ src: $r('app.string.example_url'), controller: this.controller })
        .onErrorReceive((event) => {
          if (event) {
            // 获取通过setCustomErrorCode设置、由Web内核透传的自定义错误码。
            console.error('getCustomErrorCode:' + event.error.getCustomErrorCode());
            // 获取网络错误码。
            console.error('getErrorCode:' + event.error.getErrorCode());
          }
        })
      // [End on_error_receive_custom_error_code]
        .onControllerAttached(() => {
          try {
            this.setupDidFailWithCustomErrorCode();
            this.controller.setWebSchemeHandler('https', this.schemeHandler);
          } catch (error) {
            console.error(`ErrorCode: ${(error as BusinessError).code}, Message: ${(error as BusinessError).message}`);
          }
        })
    }
    .width('100%')
    .height('100%')
  }
}
