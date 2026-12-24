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

// [Start example_pass_obj]
import { taskpool } from '@kit.ArkTS';
import { loadPixelMap } from './pixelMapTest';
import { BusinessError } from '@kit.BasicServicesKit';

@Entry
@Component
struct Index {
  uiContext = this.getUIContext();
  @State message: string = 'Hello World';
  @State pixelMap: PixelMap | undefined = undefined;

  private async loadImageFromThread(): Promise<void> {
    const resourceMgr = this.uiContext?.getHostContext()?.resourceManager;
    // 此处的‘startIcon.png’需要开发者自行从resources/base/media下复制到工程中的resources/rawfile文件夹中，
    // 否则imageSource创建失败会导致后续无法正常执行（日志中会打印Failed to get RawFd）。
    try {
      const rawFileDescriptor = await resourceMgr?.getRawFd('startIcon.png');
      if (rawFileDescriptor === undefined) {
        this.message = 'failed';
        console.error('Failed to get RawFd');
        return;
      }
      let pixelMap = await taskpool.execute(loadPixelMap, rawFileDescriptor) as PixelMap | undefined;
      if (pixelMap) {
        this.pixelMap = pixelMap;
        this.message = 'success';
        console.info('Succeeded in creating pixelMap.');
        // 主线程释放pixelMap。由于子线程返回pixelMap时已调用setTransferDetached，所以此处能够立即释放pixelMap。
        this.pixelMap.release();
      } else {
        this.message = 'failed';
        console.error('Failed to create pixelMap.');
      }
    } catch (e) {
      this.message = 'failed';
      let error = e as BusinessError;
      console.error(`Failed to load image from thread. Code: ${error.code}, message: ${error.message}`);
    }
  }

  build() {
    RelativeContainer() {
      Text(this.message)
        .id('HelloWorld')
        .fontSize(50)
        .fontWeight(FontWeight.Bold)
        .alignRules({
          center: { anchor: '__container__', align: VerticalAlign.Center },
          middle: { anchor: '__container__', align: HorizontalAlign.Center }
        })
        .onClick(() => {
          this.loadImageFromThread();
        })
    }
    .height('100%')
    .width('100%')
  }
}
// [End example_pass_obj]

