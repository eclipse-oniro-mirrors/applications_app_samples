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
// [Start waterMarkImageAddWaterMarkFunction]
import { BusinessError } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { window } from '@kit.ArkUI';

@Entry
@Component
struct WatermarkExample {
  @State message: string = 'Watermark not set';

  private async addWaterMarkImage(resource: Resource): Promise<void> {
    const context = this.getUIContext().getHostContext();
    const unit8Array = await context?.resourceManager?.getMediaContent(resource.id);
    if (!unit8Array) {
      return;
    }
    const imageSource = image.createImageSource(unit8Array.buffer.slice(0, unit8Array.buffer.byteLength));
    const pixelMap = await imageSource.createPixelMap({
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888
    });
    await imageSource.release();
    try {
      await window.setWatermarkImageForAppWindows(pixelMap);
      this.message = 'Watermark set successfully';
    } catch (err) {
      const error = err as BusinessError;
      console.error(`Failed to set watermark. code: ${error.code}, message: ${error.message}`);
    }
  }

  build() {
    Column({ space: 12 }) {
      Text(this.message)
      Button('Set Process-level Watermark')
        .onClick(() => {
          this.addWaterMarkImage($r('app.media.startIcon'));
        })
    }
    .padding(20)
  }
}
// [End waterMarkImageAddWaterMarkFunction]
