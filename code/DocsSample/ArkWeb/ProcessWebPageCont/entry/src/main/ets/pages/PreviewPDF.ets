/*
 * Copyright (c) 2025 Huawei Device Co., Ltd.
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

// [Start web_module_create_load_pdf]
import { webview } from '@kit.ArkWeb';

@Entry
@Component
struct WebComponent {
  controller: webview.WebviewController = new webview.WebviewController();

  build() {
    Column() {
      Web({
        src:
        'https://www.example.com/test.pdf',                     // 方式一 加载网络PDF文档
          // this.getUIContext().getHostContext()!.filesDir + '/test.pdf', // 方式二 加载本地应用沙箱内PDF文档
          // 'resource://rawfile/test.pdf',                         // 方式三 本地PDF文档 (格式一)
          // $rawfile('test.pdf'),                                 // 方式三 本地PDF文档 (格式二)
          controller: this.controller
      })
        .domStorageAccess(true)
    }
  }
}
// [End web_module_create_load_pdf]

@Component
struct PdfDomStorageComponent {
  controller: webview.WebviewController = new webview.WebviewController();

  build() {
    // [Start web_module_pdf_domstorage]
    Web({ src: 'https://www.example.com/test.pdf', controller: this.controller })
      .domStorageAccess(true)
    // [End web_module_pdf_domstorage]
  }
}

@Component
struct PdfNetworkComponent {
  controller: webview.WebviewController = new webview.WebviewController();

  build() {
    // [Start web_module_pdf_network]
    Web({ 
      src: 'https://www.example.com/test.pdf',
      controller: this.controller 
    })
      .domStorageAccess(true)
    // [End web_module_pdf_network]
  }
}

@Component
struct PdfSandboxComponent {
  controller: webview.WebviewController = new webview.WebviewController();

  build() {
    // [Start web_module_pdf_sandbox]
    Web({ 
      src: this.getUIContext().getHostContext()!.filesDir + '/test.pdf',
      controller: this.controller 
    })
      .domStorageAccess(true)
      .fileAccess(true)
    // [End web_module_pdf_sandbox]
  }
}

@Component
struct PdfResourceComponent {
  controller: webview.WebviewController = new webview.WebviewController();

  build() {
    // [Start web_module_pdf_resource]
    Web({ 
      src: 'resource://rawfile/test.pdf',            // 格式一 加载本地PDF文档
      // src: $rawfile('test.pdf'),                  // 格式二 加载本地PDF文档
      controller: this.controller 
    })
      .domStorageAccess(true)
    // [End web_module_pdf_resource]
  }
}

@Component
struct PdfLoadEventComponent {
  controller: webview.WebviewController = new webview.WebviewController();

  build() {
    // [Start web_module_pdf_load_event]
    Web({ 
      src: 'https://www.example.com/test.pdf',
      controller: this.controller 
    })
      .onPdfLoadEvent(
        (eventInfo: OnPdfLoadEvent) => {
          console.info(`Load event callback called. url: ${eventInfo.url}, result: ${eventInfo.result}.`)
        }
      )
    // [End web_module_pdf_load_event]
  }
}

@Component
struct PdfScrollEventComponent {
  controller: webview.WebviewController = new webview.WebviewController();

  build() {
    // [Start web_module_pdf_scroll_event]
    Web({ 
      src: 'https://www.example.com/test.pdf',
      controller: this.controller 
    })
      .onPdfScrollAtBottom(
        (eventInfo: OnPdfScrollEvent) => {
          console.info(`Scroll at bottom callback called. url: ${eventInfo.url}.`)
        }
      ) 
    // [End web_module_pdf_scroll_event]
  }
}
