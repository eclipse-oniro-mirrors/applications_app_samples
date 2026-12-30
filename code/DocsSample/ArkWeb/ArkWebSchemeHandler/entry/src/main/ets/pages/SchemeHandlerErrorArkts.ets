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

// 业务自定义错误码，由应用侧定义，Web内核仅在onErrorReceive事件中透传。
const BUSINESS_ERROR_TOKEN_EXPIRED = 1001;
const BUSINESS_ERROR_ACCESS_DENIED = 1002;
const HTTP_STATUS_UNAUTHORIZED = 401;

// 模拟不同业务请求路径，分别触发三类错误拦截场景。
const PATH_OFFLINE = '/offline';
const PATH_AUTH_EXPIRED = '/auth-expired';
const PATH_BLOCKED = '/blocked';

@Entry
@Component
struct SchemeHandlerErrorArkts {
  controller: webview.WebviewController = new webview.WebviewController();
  schemeHandler: webview.WebSchemeHandler = new webview.WebSchemeHandler();
  @State lastRequestUrl: string = '';
  @State lastNetworkErrorCode: number = 0;
  @State lastCustomErrorCode: number = 0;
  @State errorTip: string = '点击上方按钮模拟不同拦截错误场景';

  private getErrorTip(networkCode: number, customCode: number): string {
    if (customCode === BUSINESS_ERROR_TOKEN_EXPIRED) {
      return '登录态已过期，请重新登录';
    }
    if (customCode === BUSINESS_ERROR_ACCESS_DENIED) {
      return '访问被风控策略拦截，请稍后重试';
    }
    if (networkCode === WebNetErrorList.ERR_CONNECTION_FAILED) {
      return '网络连接失败，请检查网络设置';
    }
    return '页面加载失败，请稍后重试';
  }

  private registerOfflineHandler(): void {
    // 场景1：检测到离线/连接异常时，直接结束请求并自动构造响应头。
    // [Start did_fail_v2_arkts]
    this.schemeHandler.onRequestStart((request: webview.WebSchemeHandlerRequest,
      resourceHandler: webview.WebResourceHandler) => {
      // [StartExclude did_fail_v2_arkts]
      if (!request.getRequestUrl().includes(PATH_OFFLINE)) {
        return false;
      }
      // [EndExclude did_fail_v2_arkts]
      // 直接调用didFail(WebNetErrorList.ERR_CONNECTION_FAILED, true)，自动构造一个网络请求错误ERR_CONNECTION_FAILED。
      resourceHandler.didFail(WebNetErrorList.ERR_CONNECTION_FAILED, true);
      return true;
    })
    // [End did_fail_v2_arkts]
  }

  private registerAuthExpiredHandler(): void {
    // 场景2：服务端/网关返回登录态失效（401 + 业务错误码1001），通过Response携带业务错误码。
    // [Start set_custom_error_code_arkts]
    this.schemeHandler.onRequestStart((request: webview.WebSchemeHandlerRequest,
      resourceHandler: webview.WebResourceHandler) => {
      // [StartExclude set_custom_error_code_arkts]
      if (!request.getRequestUrl().includes(PATH_AUTH_EXPIRED)) {
        return false;
      }
      // [EndExclude set_custom_error_code_arkts]
      let response = new webview.WebSchemeHandlerResponse();
      try {
        // [StartExclude set_custom_error_code_arkts]
        response.setStatus(HTTP_STATUS_UNAUTHORIZED);
        response.setStatusText('Unauthorized');
        response.setEncoding('utf-8');
        response.setHeaderByName('x-biz-error', 'token-expired', false);
        // [EndExclude set_custom_error_code_arkts]
        // 为Response设置业务自定义错误码常量（示例中为1001，表示登录态失效），Web内核不解析该错误码，仅通过onErrorReceive事件透传给应用。
        response.setCustomErrorCode(BUSINESS_ERROR_TOKEN_EXPIRED);
        // 获取当前Response的自定义错误码。
        console.info('[schemeHandler] getCustomErrorCode:' + response.getCustomErrorCode());

        // 将携带自定义错误码的Response传递给Web内核。
        resourceHandler.didReceiveResponse(response);

        // 使用网络错误码结束当前请求，Web内核触发onErrorReceive事件时将自定义错误码透传给应用。
        resourceHandler.didFail(WebNetErrorList.ERR_FAILED);
      } catch (error) {
        console.error(`[schemeHandler] ErrorCode: ${(error as BusinessError).code}, ` +
          `Message: ${(error as BusinessError).message}`);
      }
      return true;
    })
    // [End set_custom_error_code_arkts]
  }

  private registerBlockedHandler(): void {
    // 场景3：请求被本地风控拦截、无服务端响应时，直接结束请求并携带业务错误码1002。
    // [Start did_fail_with_custom_error_code_arkts]
    this.schemeHandler.onRequestStart((request: webview.WebSchemeHandlerRequest,
      resourceHandler: webview.WebResourceHandler) => {
      // [StartExclude did_fail_with_custom_error_code_arkts]
      if (!request.getRequestUrl().includes(PATH_BLOCKED)) {
        return false;
      }
      // [EndExclude did_fail_with_custom_error_code_arkts]
      // 直接调用didFail结束请求，并携带业务自定义错误码常量（示例中为1002，表示风控拦截）。
      resourceHandler.didFail(WebNetErrorList.ERR_FAILED, true, BUSINESS_ERROR_ACCESS_DENIED);
      return true;
    })
    // [End did_fail_with_custom_error_code_arkts]
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Button('断网失败')
          .fontSize(12)
          .layoutWeight(1)
          .onClick(() => {
            this.registerOfflineHandler();
            this.controller.loadUrl($r('app.string.error_offline_url'));
          })
        Button('登录失效')
          .fontSize(12)
          .layoutWeight(1)
          .onClick(() => {
            this.registerAuthExpiredHandler();
            this.controller.loadUrl($r('app.string.error_auth_expired_url'));
          })
        Button('风控拦截')
          .fontSize(12)
          .layoutWeight(1)
          .onClick(() => {
            this.registerBlockedHandler();
            this.controller.loadUrl($r('app.string.error_blocked_url'));
          })
        Button('正常加载')
          .fontSize(12)
          .layoutWeight(1)
          .onClick(() => {
            this.controller.loadUrl($r('app.string.example_url'));
          })
      }
      .width('100%')
      .padding({ top: 8, left: 8, right: 8 })

      Column({ space: 4 }) {
        Text(`提示：${this.errorTip}`).fontSize(14).fontWeight(FontWeight.Medium)
        Text(`网络错误码：${this.lastNetworkErrorCode} | 自定义错误码：${this.lastCustomErrorCode}`).fontSize(12)
        if (this.lastRequestUrl) {
          Text(`请求地址：${this.lastRequestUrl}`)
            .fontSize(12)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .padding(10)
      .backgroundColor('#F2F3F5')
      .alignItems(HorizontalAlign.Start)

      // [Start on_error_receive_custom_error_code]
      Web({ src: 'https://www.example.com', controller: this.controller })
        .onErrorReceive((event) => {
          if (event) {
            // 获取通过setCustomErrorCode设置、由Web内核透传的自定义错误码。
            console.error('getCustomErrorCode:' + event.error.getCustomErrorCode());
            // 获取网络错误码。
            console.error('getErrorCode:' + event.error.getErrorCode());
            // [StartExclude on_error_receive_custom_error_code]
            const customErrorCode = event.error.getCustomErrorCode();
            const networkErrorCode = event.error.getErrorCode();
            this.lastRequestUrl = event.request.getRequestUrl();
            this.lastCustomErrorCode = customErrorCode;
            this.lastNetworkErrorCode = networkErrorCode;
            this.errorTip = this.getErrorTip(networkErrorCode, customErrorCode);
            // [EndExclude on_error_receive_custom_error_code]
          }
        })
      // [End on_error_receive_custom_error_code]
        .onControllerAttached(() => {
          try {
            this.registerOfflineHandler();
            this.controller.setWebSchemeHandler('https', this.schemeHandler);
          } catch (error) {
            console.error(`ErrorCode: ${(error as BusinessError).code}, ` +
              `Message: ${(error as BusinessError).message}`);
          }
        })
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }
}
