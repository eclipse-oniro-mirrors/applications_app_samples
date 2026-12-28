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
import { picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import recorder, { RecorderFrameCapture } from 'librecorder.so';
import { MediaDocumentExport } from './MediaDocumentExport';

const JPEG_QUALITY: number = 92;
const JPEG_FORMAT: string = 'image/jpeg';

// 录制抓拍读取Buffer输入的下一帧NV12像素，编码为JPEG后由用户选择保存位置。
export class RecorderSnapshotController {
  static async captureAndSave(context: common.Context): Promise<boolean> {
    const pending: Promise<RecorderFrameCapture> = recorder.captureFrame();
    const frame: RecorderFrameCapture = await pending;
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
    options.newFileNames = ['avcodec-recording.jpg'];
    const targets: string[] = await new picker.DocumentViewPicker(context).save(options);
    return targets.length > 0 && await MediaDocumentExport.writeBytes(targets[0], bytes);
  }
}
