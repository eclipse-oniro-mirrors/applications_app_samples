/*
* Copyright (C) 2026 Huawei Device Co., Ltd.
* Licensed under the Apache License, Version 2.0 (the "License");
* you may not use this file except in compliance with the License.
* You may obtain a copy of the License at
*
* http://www.apache.org/licenses/LICENSE-2.0
*
* Unless required by applicable law or agreed to in writing, software
* distributed under the License is distributed on an "AS IS" BASIS,
* WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
* See the License for the specific language governing permissions and
* limitations under the License.
*/

// [Start occupy]
import { avSession as AVSessionManager } from '@kit.AVSessionKit';
// [StartExclude occupy]
let globalLogUpdate: ((msg: string, isError: boolean) => void) | undefined;
// [EndExclude occupy]

@Entry
@Component
struct Index {
  @State message: string = 'hello world';
  // [StartExclude occupy]
  @State logMessages: string = '';
  aboutToAppear(): void {
    globalLogUpdate = (msg, isError) => this.updateLogInfo(msg, isError);
  }
  updateLogInfo(msg: string, isError: boolean): void {
    const timestamp = new Date().toLocaleTimeString();
    const prefix = isError ? '[ERROR]' : '[INFO]';
    this.logMessages = `[${timestamp}] ${prefix} ${msg}`;
  }
  // [EndExclude occupy]

  build() {
    Column() {
      // [StartExclude occupy]
      Text(this.logMessages)
        .fontSize(12)
        .fontColor('#52C41A')
        .width('90%')
        .padding(10)
        .backgroundColor('#F0F0F0')
        .borderRadius(8)
        .margin({ bottom: 10 })
      // [EndExclude occupy]
      Text(this.message)
        .onClick(async () => {
          try {
            let context = this.getUIContext().getHostContext() as Context;
            // 模块A：创建会话并注册抢占监听。
            let type: AVSessionManager.AVSessionType = 'audio';
            let session = await AVSessionManager.createAVSession(context, 'SESSION_NAME', type);
            session.onOccupiedLost((moduleName: string) => {
              console.info(`Session is occupied by: ${moduleName}, stop current business.`);
              // 模块A停止当前播放业务。
            });
            await session.activate();

            // 模块B：获取已有会话并抢占。
            let existingSession = await AVSessionManager.getAVSession(context);
            await existingSession.occupy('video_module');
            // 模块B设置新的元数据和播放状态。
            // [StartExclude occupy]
            if (globalLogUpdate) {
              globalLogUpdate('Occupy session successfully', false);
            }
            session.destroy((err) => {
              if (err) {
                console.error(`Failed to destroy session. Code: ${err.code}, message: ${err.message}`);
              } else {
                console.info(`Destroy : SUCCESS `);
              }
            });
            // [EndExclude occupy]
          } catch (err) {
            console.error(`AVSession occupy Error: Code: ${err.code}, message: ${err.message}`);
            // [StartExclude occupy]
            if (globalLogUpdate) {
              globalLogUpdate(`AVSession occupy Error: Code: ${err.code}, message: ${err.message}`, true);
            }
            // [EndExclude occupy]
          }
        })
    }
    .width('100%')
    .height('100%')
  }
}
// [End occupy]
