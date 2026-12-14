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

import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import player, { NativeFrameCapture } from 'libplayer.so';
import { LocalizedText } from '../common/LocalizedText';
import { MediaDocumentExport } from './MediaDocumentExport';

const CAPTURE_POLL_INTERVAL_MS: number = 100;
const CAPTURE_TIMEOUT_MS: number = 2000;
const JPEG_QUALITY: number = 92;
const JPEG_FORMAT: string = 'image/jpeg';
const EMPTY_FRAME_WIDTH: number = 0;

// 截图只读取解码输出的可读像素。文件选择器返回后才打开保存目标。
export class FrameCaptureController {
  static async captureAndSave(context: common.Context): Promise<boolean> {
    const frame: NativeFrameCapture | undefined = await FrameCaptureController.readFrame();
    if (frame === undefined || frame.width <= EMPTY_FRAME_WIDTH) {
      throw new Error(LocalizedText.get($r('app.string.playback_capture_unavailable')));
    }
    const pixelMap: image.PixelMap = await image.createPixelMap(frame.rgba, {
      size: { width: frame.width, height: frame.height },
      srcPixelFormat: image.PixelMapFormat.RGBA_8888,
      pixelFormat: image.PixelMapFormat.RGBA_8888
    });
    const packer: image.ImagePacker = image.createImagePacker();
    let bytes: ArrayBuffer;
    try {
      bytes = await packer.packing(pixelMap, { format: JPEG_FORMAT, quality: JPEG_QUALITY });
    } finally {
      await packer.release();
      await pixelMap.release();
    }
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = ['avcodec-frame.jpg'];
    const targets: string[] = await new picker.DocumentViewPicker(context).save(options);
    return targets.length > 0 && await MediaDocumentExport.writeBytes(targets[0], bytes);
  }

  private static readFrame(): Promise<NativeFrameCapture | undefined> {
    return new Promise<NativeFrameCapture | undefined>((resolve: (frame: NativeFrameCapture | undefined) => void) => {
      player.requestFrameCapture();
      const startedAt: number = Date.now();
      const timer: number = setInterval(() => {
        const frame: NativeFrameCapture | undefined = player.getFrameCapture();
        if (frame !== undefined || Date.now() - startedAt >= CAPTURE_TIMEOUT_MS) {
          clearInterval(timer);
          resolve(frame);
        }
      }, CAPTURE_POLL_INTERVAL_MS);
    });
  }
}
