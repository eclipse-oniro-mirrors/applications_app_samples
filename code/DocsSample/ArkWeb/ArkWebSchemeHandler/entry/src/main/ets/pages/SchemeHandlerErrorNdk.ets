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
import { webview, WebNetErrorList } from '@kit.ArkWeb';

const BUSINESS_ERROR_TOKEN_EXPIRED = 1001;
const BUSINESS_ERROR_ACCESS_DENIED = 1002;

@Entry
@Component
struct SchemeHandlerErrorNdk {
  myController: webview.WebviewController = new webview.WebviewController('scheme-handler-error');
  @State lastRequestUrl: string = '';
  @State lastNetworkErrorCode: number = 0;
  @State lastCustomErrorCode: number = 0;
  @State errorTip: string = '点击上方按钮模拟不同Native侧拦截错误场景';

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

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Button('断网失败')
          .fontSize(12)
          .layoutWeight(1)
          .onClick(() => {
            this.myController.loadUrl($r('app.string.error_offline_url'));
          })
        Button('登录失效')
          .fontSize(12)
          .layoutWeight(1)
          .onClick(() => {
            this.myController.loadUrl($r('app.string.error_auth_expired_url'));
          })
        Button('风控拦截')
          .fontSize(12)
          .layoutWeight(1)
          .onClick(() => {
            this.myController.loadUrl($r('app.string.error_blocked_url'));
          })
        Button('正常加载')
          .fontSize(12)
          .layoutWeight(1)
          .onClick(() => {
            this.myController.loadUrl($r('app.string.example_url'));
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

      Web({ src: $r('app.string.example_url'), controller: this.myController })
        .javaScriptAccess(true)
        .onControllerAttached(() => {
          testNapi.setErrorSchemeHandler();
        })
        .onErrorReceive((event) => {
          if (event) {
            const customErrorCode = event.error.getCustomErrorCode();
            const networkErrorCode = event.error.getErrorCode();
            console.error('getCustomErrorCode:' + customErrorCode);
            console.error('getErrorCode:' + networkErrorCode);
            this.lastRequestUrl = event.request.getRequestUrl();
            this.lastCustomErrorCode = customErrorCode;
            this.lastNetworkErrorCode = networkErrorCode;
            this.errorTip = this.getErrorTip(networkErrorCode, customErrorCode);
          }
        })
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }
}
