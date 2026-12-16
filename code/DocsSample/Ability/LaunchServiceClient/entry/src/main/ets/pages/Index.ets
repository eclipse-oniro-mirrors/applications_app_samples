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

import { hilog } from '@kit.PerformanceAnalysisKit';
import { launchServiceManager } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { rpc } from '@kit.IPCKit';

const TAG: string = 'LaunchServiceClient';
const COMMAND_ADD: number = 1001;
const INTERFACE_TOKEN: string = 'com.samples.launchserviceservice.DemoDaemonIpc';

@Entry
@Component
struct Index {
  private connectionId: number = -1;
  private remote: rpc.IRemoteObject | null = null;

  // [Start launch_service_start]
  private startDaemon(): void {
    const descriptor: launchServiceManager.LaunchServiceDescriptor = {
      bundleName: 'com.samples.launchserviceservice',
      moduleName: 'entry',
      serviceName: 'DemoDaemon'
    };
    try {
      launchServiceManager.start(descriptor).then(() => {
        hilog.info(0x0000, TAG, 'DemoDaemon start success');
      }).catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'DemoDaemon start failed: %{public}s', `${error.code} ${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'DemoDaemon start failed: %{public}s', `${err.code} ${err.message}`);
    }
  }
  // [End launch_service_start]

  // [Start launch_service_stop]
  private stopDaemon(): void {
    const descriptor: launchServiceManager.LaunchServiceDescriptor = {
      bundleName: 'com.samples.launchserviceservice',
      moduleName: 'entry',
      serviceName: 'DemoDaemon'
    };
    try {
      launchServiceManager.stop(descriptor).then(() => {
        hilog.info(0x0000, TAG, 'DemoDaemon stop success');
      }).catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'DemoDaemon stop failed: %{public}s', `${error.code} ${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'DemoDaemon stop failed: %{public}s', `${err.code} ${err.message}`);
    }
  }
  // [End launch_service_stop]

  // [Start launch_service_connect]
  private connectDaemon(): void {
    const callback: launchServiceManager.LaunchServiceConnectCallback = {
      onConnect: (descriptor: launchServiceManager.LaunchServiceDescriptor, remote: rpc.IRemoteObject): void => {
        this.remote = remote;
        hilog.info(0x0000, TAG, 'DemoDaemonIpc connect success');
      },
      onDisconnect: (descriptor: launchServiceManager.LaunchServiceDescriptor): void => {
        this.remote = null;
        this.connectionId = -1;
        hilog.info(0x0000, TAG, 'DemoDaemonIpc disconnected');
      },
      onFailed: (code: number): void => {
        hilog.error(0x0000, TAG, 'DemoDaemonIpc connect failed: %{public}d', code);
      }
    };
    try {
      const descriptor: launchServiceManager.LaunchServiceDescriptor = {
        bundleName: 'com.samples.launchserviceservice',
        moduleName: 'entry',
        serviceName: 'DemoDaemonIpc'
      };
      this.connectionId = launchServiceManager.connectService(descriptor, callback);
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'DemoDaemonIpc connect failed: %{public}s', `${err.code} ${err.message}`);
    }
  }
  // [End launch_service_connect]

  // [Start launch_service_disconnect]
  private disconnectDaemon(): void {
    if (this.connectionId <= 0) {
      hilog.warn(0x0000, TAG, 'DemoDaemonIpc not connected');
      return;
    }
    try {
      launchServiceManager.disconnectService(this.connectionId).then(() => {
        hilog.info(0x0000, TAG, 'DemoDaemonIpc disconnect success');
        this.remote = null;
        this.connectionId = -1;
      }).catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'DemoDaemonIpc disconnect failed: %{public}s', `${error.code} ${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'DemoDaemonIpc disconnect failed: %{public}s', `${err.code} ${err.message}`);
    }
  }
  // [End launch_service_disconnect]

  // [Start launch_service_call_add]
  private async callAdd(): Promise<void> {
    if (this.remote === null) {
      hilog.warn(0x0000, TAG, 'DemoDaemonIpc not connected, connect first');
      return;
    }
    const data = rpc.MessageSequence.create();
    const reply = rpc.MessageSequence.create();
    const option = new rpc.MessageOption();
    try {
      data.writeInterfaceToken(INTERFACE_TOKEN);
      data.writeInt(10);
      data.writeInt(20);
      const result: rpc.RequestResult = await this.remote.sendMessageRequest(COMMAND_ADD, data, reply, option);
      if (result.errCode !== 0) {
        hilog.error(0x0000, TAG, 'call add failed: %{public}d', result.errCode);
        return;
      }
      const sum: number = reply.readInt();
      hilog.info(0x0000, TAG, 'add(10, 20) = %{public}d', sum);
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'call add failed: %{public}s', `${err.code} ${err.message}`);
    } finally {
      data.reclaim();
      reply.reclaim();
    }
  }
  // [End launch_service_call_add]

  build() {
    Column({ space: 20 }) {
      Text('LaunchService Client')
        .fontSize($r('app.float.page_text_font_size'))
        .fontWeight(FontWeight.Bold)

      Button('Start DemoDaemon')
        .width('80%')
        .onClick(() => {
          this.startDaemon();
        })

      Button('Stop DemoDaemon')
        .width('80%')
        .onClick(() => {
          this.stopDaemon();
        })

      Button('Connect DemoDaemonIpc')
        .width('80%')
        .onClick(() => {
          this.connectDaemon();
        })

      Button('Disconnect DemoDaemonIpc')
        .width('80%')
        .onClick(() => {
          this.disconnectDaemon();
        })

      Button('Call Add')
        .width('80%')
        .onClick(() => {
          this.callAdd();
        })
    }
    .height('100%')
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }
}
