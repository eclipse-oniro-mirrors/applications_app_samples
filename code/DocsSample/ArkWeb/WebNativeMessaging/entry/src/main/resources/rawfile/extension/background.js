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

// [Start web_native_messaging_background_connect]
let port = null;
// 监听来自main.js的信息
chrome.runtime.onMessage.addListener(
  function (request, sender, sendResponse) {
    if (request.type === 'sendMessage') {
      if (port == null) {
        connectToNativeHost();
      }
      port.postMessage(request.message); // 向应用程序发送信息
    }
    return true; // 保持消息通道开放
});
function connectToNativeHost() {
  let bundleName = 'com.example.app'; // 插件对应应用的bundleName
  port = chrome.runtime.connectNative(bundleName); // 根据bundleName名得到通信端口port
  port.onMessage.addListener(onNativeMessage); // 监听native应用程序是否发来消息
  port.onDisconnect.addListener(onDisconnected); // 监听是否断开连接
}
 // 接收到来自native程序的消息时触发
async function onNativeMessage(message) {
  console.info('接收到从本地应用程序发送来的消息：' + JSON.stringify(message)); // 示例中的pong
}
// 断开连接时触发
function onDisconnected() {
  port = null;
}
// [End web_native_messaging_background_connect]

// [Start web_native_messaging_background_send]
function sendNativeMessage() {
  let bundleName = 'com.example.app'; // 插件对应应用的bundleName
  let nativeMessage = 'ping'; // 插件要发给应用的内容
  chrome.runtime.sendNativeMessage(
    bundleName,
    {message: nativeMessage},
    function(response) {
    // 收到一次应用回复的信息后断开连接
    console.info('sendNativeMessage收到应用程序响应:', JSON.stringify(response));
    }
  );
}
// [End web_native_messaging_background_send]
