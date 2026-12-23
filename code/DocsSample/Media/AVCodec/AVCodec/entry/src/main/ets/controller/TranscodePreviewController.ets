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

import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import transcoder, { TranscodeRequest, TranscodeStatus } from 'libtranscoder.so';
import { MediaFileActivity } from '../model/MediaFileActivity';
import { LocalizedText } from '../common/LocalizedText';
import { TranscodeFileCloser } from './TranscodeFileCloser';

interface TranscodePreviewImages {
  processed?: image.PixelMap;
  original?: image.PixelMap;
}

@Observed
export class TranscodePreviewController {
  public processed: image.PixelMap | undefined = undefined;
  public original: image.PixelMap | undefined = undefined;
  public showOriginal: boolean = false;
  public position: number = 0;
  public actualTimeMs: number = 0;
  public configuration: string = '';
  private sequence: number = 0;

  clear(): void {
    this.sequence++;
    const processed: image.PixelMap | undefined = this.processed;
    const original: image.PixelMap | undefined = this.original;
    this.processed = undefined;
    this.original = undefined;
    this.configuration = '';
    this.actualTimeMs = 0;
    if (processed !== undefined) { void processed.release().catch((): void => {}); }
    if (original !== undefined) { void original.release().catch((): void => {}); }
  }

  async load(uri: string, request: TranscodeRequest, configuration: string): Promise<boolean> {
    this.clear();
    const sequence: number = this.sequence;
    let file: fileIo.File | undefined = undefined;
    let closed: boolean = true;
    const images: TranscodePreviewImages = {};
    try {
      let actualTimeMs: number | undefined = undefined;
      try {
        file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
        actualTimeMs = await this.loadFile(file, sequence, request, images);
      } finally {
        closed = await TranscodeFileCloser.close(file, 'transcode.preview');
      }
      if (!closed) { throw new Error('Transcode file close unconfirmed'); }
      if (sequence !== this.sequence || actualTimeMs === undefined) { return false; }
      this.processed = images.processed;
      this.original = images.original;
      this.actualTimeMs = actualTimeMs;
      this.configuration = configuration;
      images.processed = undefined;
      images.original = undefined;
      return true;
    } finally {
      if (images.processed !== undefined) { await images.processed.release().catch((): void => {}); }
      if (images.original !== undefined) { await images.original.release().catch((): void => {}); }
    }
  }

  private async loadFile(file: fileIo.File, sequence: number, request: TranscodeRequest,
    images: TranscodePreviewImages): Promise<number | undefined> {
    if (sequence !== this.sequence) { return undefined; }
    request.inputFd = file.fd;
    request.audioMode = 2;
    // Pixel preview uses a synchronous decoder that exposes readable Buffers.
    request.useSurfaceInput = false;
    request.gpuProcessing = false;
    const result: TranscodeStatus = await transcoder.preview(request);
    if (result.cleanupUnconfirmed === true) {
      MediaFileActivity.blockUnconfirmedCleanup();
      throw new Error(LocalizedText.get($r('app.string.transcode_close_unconfirmed')));
    }
    if (sequence !== this.sequence) { return undefined; }
    if (result.state !== 2) { throw new Error(result.detail || 'Preview image unavailable'); }
    images.processed = await this.bitmap(result.previewRgba, result.previewWidth, result.previewHeight);
    images.original = await this.bitmap(result.originalRgba, result.originalWidth, result.originalHeight);
    return result.previewTimeMs ?? request.previewTimeMs ?? 0;
  }

  private async bitmap(bytes?: ArrayBuffer, width: number = 0, height: number = 0): Promise<image.PixelMap> {
    if (bytes === undefined || width <= 0 || height <= 0 || bytes.byteLength !== width * height * 4) {
      throw new Error('Invalid preview pixels');
    }
    return image.createPixelMap(bytes, {
      size: { width: width, height: height }, pixelFormat: image.PixelMapFormat.RGBA_8888, editable: false
    });
  }
}
