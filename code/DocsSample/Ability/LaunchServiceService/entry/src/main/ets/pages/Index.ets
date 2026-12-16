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

const TAG: string = 'LaunchServiceService';

@Entry
@Component
struct Index {
  // [Start launch_service_register]
  private registerDaemon(): void {
    const descriptor: launchServiceManager.LaunchServiceDescriptor = {
      bundleName: 'com.samples.launchserviceservice',
      moduleName: 'entry',
      serviceName: 'DemoDaemon'
    };
    try {
      launchServiceManager.register(descriptor).then(() => {
        hilog.info(0x0000, TAG, 'DemoDaemon register success');
      }).catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'DemoDaemon register failed: %{public}s', `${error.code} ${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'DemoDaemon register failed: %{public}s', `${err.code} ${err.message}`);
    }
  }
  // [End launch_service_register]

  // [Start launch_service_unregister]
  private unregisterDaemon(): void {
    const descriptor: launchServiceManager.LaunchServiceDescriptor = {
      bundleName: 'com.samples.launchserviceservice',
      moduleName: 'entry',
      serviceName: 'DemoDaemon'
    };
    try {
      launchServiceManager.unregister(descriptor).then(() => {
        hilog.info(0x0000, TAG, 'DemoDaemon unregister success');
      }).catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'DemoDaemon unregister failed: %{public}s', `${error.code} ${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'DemoDaemon unregister failed: %{public}s', `${err.code} ${err.message}`);
    }
  }
  // [End launch_service_unregister]

  private registerDaemonIpc(): void {
    const descriptor: launchServiceManager.LaunchServiceDescriptor = {
      bundleName: 'com.samples.launchserviceservice',
      moduleName: 'entry',
      serviceName: 'DemoDaemonIpc'
    };
    try {
      launchServiceManager.register(descriptor).then(() => {
        hilog.info(0x0000, TAG, 'DemoDaemonIpc register success');
      }).catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'DemoDaemonIpc register failed: %{public}s', `${error.code} ${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'DemoDaemonIpc register failed: %{public}s', `${err.code} ${err.message}`);
    }
  }

  private unregisterDaemonIpc(): void {
    const descriptor: launchServiceManager.LaunchServiceDescriptor = {
      bundleName: 'com.samples.launchserviceservice',
      moduleName: 'entry',
      serviceName: 'DemoDaemonIpc'
    };
    try {
      launchServiceManager.unregister(descriptor).then(() => {
        hilog.info(0x0000, TAG, 'DemoDaemonIpc unregister success');
      }).catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'DemoDaemonIpc unregister failed: %{public}s', `${error.code} ${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'DemoDaemonIpc unregister failed: %{public}s', `${err.code} ${err.message}`);
    }
  }

  build() {
    Column({ space: 20 }) {
      Text('LaunchService Service')
        .fontSize($r('app.float.page_text_font_size'))
        .fontWeight(FontWeight.Bold)

      Button('Register DemoDaemon')
        .width('80%')
        .onClick(() => {
          this.registerDaemon();
        })

      Button('Unregister DemoDaemon')
        .width('80%')
        .onClick(() => {
          this.unregisterDaemon();
        })

      Button('Register DemoDaemonIpc')
        .width('80%')
        .onClick(() => {
          this.registerDaemonIpc();
        })

      Button('Unregister DemoDaemonIpc')
        .width('80%')
        .onClick(() => {
          this.unregisterDaemonIpc();
        })
    }
    .height('100%')
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }
}
