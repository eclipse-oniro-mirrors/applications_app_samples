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

import { Entry, Text, Column, Component, Button, ClickEvent } from '@ohos.arkui.component'
import { State } from '@ohos.arkui.stateManagement'
import hilog from '@ohos.hilog'
import { UIAbility, Want, common } from '@kit.AbilityKit';
import webNativeMessagingExtensionManager from '@ohos.web.webNativeMessagingExtensionManager';
// [Start web_native_messaging_get_manifest_data_sta]
import dataShare from '@ohos.data.dataShare';

class ExtensionConfig {
  abilityName:string = '';
  allowed_origins:string[] = new Array<string>();
}

async function getManifestData(bundleName:string, connectExtensionOrigin:string) {
  try {
    // 调用dataShare接口获取extension配置
    const dsProxyHelper = await dataShare.createDataProxyHandle();
    const urisToGet = [`datashareproxy://${bundleName}/browserNativeMessagingHosts`];
    const config : dataShare.DataProxyConfig = {
      type: dataShare.DataProxyType.SHARED_CONFIG,
    };
    const results = await dsProxyHelper.get(urisToGet, config);
    let foundValid = false;
    for (let i = 0; i < results.length; i++) {
      try {
        const result = results[i];
        const json = result.value;
        if (typeof json !== "string") {
          continue;
        }
        let jsonStr:string = json as string;
        let parameters : Record<string, Any> = {
          "abilityName":"",
          'allowed_origins': new Array<string>(),
        }
        let info:ExtensionConfig = new ExtensionConfig();
        info.abilityName = parameters['abilityName'] as string;
        info.allowed_origins = parameters['allowed_origins'] as string[];
        Object.assign(parameters, jsonStr);
        // let info:ExtensionConfig = JSON.parse(jsonStr,  new ExtensionConfig());
        if (info.abilityName) {
          console.info('Native message json info is ok');
          if (!Array.isArray(info.allowed_origins)) {
            info.allowed_origins = [info.allowed_origins[0]];
          }
          if (!info.allowed_origins.includes(connectExtensionOrigin)) {
            console.error('Origin not allowed, continue searching');
            continue;
          }
          foundValid = true;
          break;
        }
      } catch (error) {
        console.error('NativeMessage JSON parse error:', error);
      }
    }
    if (!foundValid) {
      console.error('NativeMessage JSON no valid manifest found');
    } else {
      console.info('NativeMessage allowed_origins match ok');
    }
  } catch (error) {
    console.error('Error getting config:', error);
  }
}
// [End web_native_messaging_get_manifest_data_sta]

// [Start web_native_messaging_connect_native_sta]
import UIAbility from '@ohos.app.ability.UIAbility';
import Want from '@ohos.app.ability.Want';
import common from '@ohos.app.ability.common';
import webNativeMessagingExtensionManager from '@ohos.web.webNativeMessagingExtensionManager';

class ConnectionCallback implements webNativeMessagingExtensionManager.WebExtensionConnectionCallback {
onConnect(connection:webNativeMessagingExtensionManager.ConnectionNativeInfo) {
  // connected
  console.info(`onConnect id ${connection.connectionId} is connected`);
}
onDisconnect(connection:webNativeMessagingExtensionManager.ConnectionNativeInfo) {
  // disconnect
  console.error(`onDisconnect id ${connection.connectionId} is connected`);
}
onFailed(code:webNativeMessagingExtensionManager.NmErrorCode, errMsg:string) {
  console.error(`onFailed error code is ${code}, errMsg is ${errMsg}`);
}
}

function connectNative(abilityContext: common.UIAbilityContext, bundleName: string, abilityName: string,
connectExtensionOrigin: string, readPipe: number, writePipe: number) : void {
try {

  let parameters = new Record<string, Object>();
  parameters.set("ohos.arkweb.messageReadPipe", readPipe)
  parameters.set("ohos.arkweb.messageWritePipe", writePipe)
  parameters.set("ohos.arkweb.extensionOrigin", connectExtensionOrigin)
  let wantInfo:Want = {
    bundleName: bundleName,
    abilityName: abilityName,
    parameters: parameters,
  };

  let options : ConnectionCallback = new ConnectionCallback;
  let connectId = webNativeMessagingExtensionManager.connectNative(abilityContext, wantInfo, options);
  console.info(`innerWebNativeMessageManager  connectionId : ${connectId}` );
} catch (error) {
  console.error(`inner callback error Message: ${JSON.stringify(error)}`);
}
}

// [End web_native_messaging_connect_native_sta]

// [Start web_native_messaging_disconnect_native_sta]
import webNativeMessagingExtensionManager from '@ohos.web.webNativeMessagingExtensionManager';

function disconnencNative(connectId: int) : void {
  console.info(`NativeMessageDisconnect start connectionId is ${connectId}`);
  webNativeMessagingExtensionManager.disconnectNative(connectId);
}

// [End web_native_messaging_disconnect_native_sta]

@Entry
@Component
struct Index {
  @State stateVar: string = 'state var';
  message: string = 'var';
  i: int = 0;

  changeValue() {
    this.stateVar += '~'
  }

  build() {
    Column(undefined) {
      Button("getManifestData")
        .onClick((e: ClickEvent) => {
          getManifestData("com.example.myapplication", "chrome-extension://knldjmfmopnpolahpmmgbagdohdnhkik/");
        })
      Button("connect")
        .onClick((e: ClickEvent) => {
          connectNative(this.getUIContext().getHostContext() as common.UIAbilityContext, "com.example.myapplication",
            "MyWebNativeMessageExtAbility", "chrome-extension:\/\/knldjmfmopnpolahpmmgbagdohdnhkik\/", 11, 15);
        })
      Button("disconnect")
        .onClick((e: ClickEvent) => {
          disconnencNative(this.i++);
        })
      Text(this.stateVar).fontSize(20)
      Child({ stateVar: this.stateVar })
    }
  }
}

@Component
struct Child {
  @State stateVar: string = 'Child';

  build() {
    Text(this.stateVar).fontSize(50)
  }
}
