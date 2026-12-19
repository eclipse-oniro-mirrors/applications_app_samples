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
// [Start AIcreatePixelMap]
import { image } from '@kit.ImageKit';

@Entry
@Component
struct AICreatePixelMap {
  @State imagePixelMap: image.PixelMap | undefined = undefined;

  async aboutToAppear(): Promise<void> {
    this.imagePixelMap = await this.createPixelMap($r('app.media.startIcon'));
  }

  build() {
    Image(this.imagePixelMap)
      .enableAnalyzer(true)
      .width(200)
      .height(200)
  }

  private async createPixelMap(resource: Resource): Promise<image.PixelMap | undefined> {
    const unit8Array = await this.getUIContext().getHostContext()?.resourceManager?.getMediaContent(resource.id);
    if (!unit8Array) {
      return undefined;
    }
    const imageSource = image.createImageSource(unit8Array.buffer.slice(0, unit8Array.buffer.byteLength));
    const pixelMap: image.PixelMap = await imageSource.createPixelMap({
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888
    });
    await imageSource.release();
    return pixelMap;
  }
}
// [End AIcreatePixelMap]
