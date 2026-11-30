/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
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


import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { media } from '@kit.MediaKit';
import player, { MediaInfo, NativeSeekPreview } from 'libplayer.so';
import { PlaybackViewModel } from '../viewmodel/PlaybackViewModel';
import { CommonConstants as Const } from '../common/CommonConstants';
import Logger from '../common/utils/Logger';

const TAG: string = 'SeekPreview';
const SEEK_PREVIEW_INTERVAL_MS: number = 100;
const SEEK_PREVIEW_WIDTH: number = 320;
const SEEK_PREVIEW_HEIGHT: number = 180;

export class SeekPreviewController {
  private seekPreviewTimer: number = 0;
  private seekPreviewRequestId: number = 0;
  private seekPreviewGeneration: number = 0;
  private seekPreviewFetchRunning: boolean = false;
  private seekPreviewLastFetchTimeMs: number = 0;

  private model: PlaybackViewModel;
  private getSource: () => string | null;
  private getMediaInfo: () => MediaInfo | undefined;

  constructor(model: PlaybackViewModel, getSource: () => string | null,
    getMediaInfo: () => MediaInfo | undefined) {
    this.model = model;
    this.getSource = getSource;
    this.getMediaInfo = getMediaInfo;
  }

  reset(): void {
    this.cancelSeekPreviewRequest();
    this.releaseSeekPreviewFrame();
    this.seekPreviewLastFetchTimeMs = 0;
  }

  releaseSeekPreviewFrame(): void {
    if (this.model.seekPreviewFrame === undefined) {
      return;
    }
    const frame = this.model.seekPreviewFrame;
    this.model.seekPreviewFrame = undefined;
    this.releaseFrame(frame);
  }

  cancelSeekPreviewRequest(): void {
    // 松手和换视频会结束本次预览，普通的位置更新只合并请求，不作废已在生成的帧。
    this.seekPreviewGeneration++;
    this.seekPreviewRequestId++;
    this.model.seekPreviewVisible = false;
    this.model.seekPreviewFailed = false;
    if (this.seekPreviewTimer !== 0) {
      clearTimeout(this.seekPreviewTimer);
      this.seekPreviewTimer = 0;
    }
  }

  scheduleSeekPreview(): void {
    if (!this.model.isSeeking || !this.model.hasVideo || this.getSource() === null) {
      return;
    }
    this.model.seekPreviewVisible = true;
    this.seekPreviewRequestId++;
    if (this.seekPreviewTimer !== 0 || this.seekPreviewFetchRunning) {
      return;
    }
    const elapsedMs = Date.now() - this.seekPreviewLastFetchTimeMs;
    const delayMs = Math.max(0, SEEK_PREVIEW_INTERVAL_MS - elapsedMs);
    this.seekPreviewTimer = setTimeout(() => {
      this.seekPreviewTimer = 0;
      this.seekPreviewLastFetchTimeMs = Date.now();
      this.fetchSeekPreview(this.model.seekPreviewUs, this.seekPreviewRequestId,
        this.seekPreviewGeneration);
    }, delayMs);
  }

  async fetchSeekPreview(targetUs: number, requestId: number, generation: number): Promise<void> {
    const source: string | null = this.getSource();
    if (this.seekPreviewFetchRunning || source === null || !this.model.seekPreviewVisible ||
      generation !== this.seekPreviewGeneration) {
      return;
    }
    this.seekPreviewFetchRunning = true;
    let previewFile: fileIo.File | undefined = undefined;
    try {
      const elementary: boolean = this.preparePreviewGeometry();
      previewFile = fileIo.openSync(source, fileIo.OpenMode.READ_ONLY);
      const previewFileState = fileIo.statSync(previewFile.fd);
      const isPortraitPreview = this.model.seekPreviewRotation === 90 ||
        this.model.seekPreviewRotation === 270;
      const width: number = isPortraitPreview ? SEEK_PREVIEW_HEIGHT : SEEK_PREVIEW_WIDTH;
      const height: number = isPortraitPreview ? SEEK_PREVIEW_WIDTH : SEEK_PREVIEW_HEIGHT;
      const frame: PixelMap | undefined = elementary ?
        await this.fetchNativeFrame(previewFile.fd, previewFileState.size, targetUs, width, height) :
        await this.fetchSystemFrame(source, generation, previewFile.fd, previewFileState.size, targetUs, width, height);
      if (frame === undefined) {
        return;
      }
      // 同一次拖动中先显示已取到的帧，再处理最新位置，避免连续移动时始终没有预览。
      if (!this.isCurrent(source, generation)) {
        this.releaseFrame(frame);
        return;
      }
      this.releaseSeekPreviewFrame();
      this.model.seekPreviewFrame = frame;
      this.model.seekPreviewFailed = false;
    } catch (error) {
      if (this.isCurrent(source, generation) && !this.model.seekPreviewFailed) {
        this.model.seekPreviewFailed = true;
        Logger.error(TAG, 'Fetch seek preview failed: ' + JSON.stringify(error));
      }
    } finally {
      if (previewFile !== undefined) {
        try {
          fileIo.closeSync(previewFile);
        } catch (error) {
          Logger.error(TAG, 'Close seek preview file failed: ' + JSON.stringify(error));
        }
      }
      this.seekPreviewFetchRunning = false;
      if (this.model.isSeeking && this.model.seekPreviewVisible &&
        (generation !== this.seekPreviewGeneration ||
        requestId !== this.seekPreviewRequestId)) {
        this.scheduleSeekPreview();
      }
    }
  }

  private isCurrent(source: string, generation: number): boolean {
    return this.model.isSeeking && this.model.seekPreviewVisible &&
      generation === this.seekPreviewGeneration && source === this.getSource();
  }

  private preparePreviewGeometry(): boolean {
    try {
      const mediaInfo: MediaInfo = this.getMediaInfo() ?? player.getMediaInfo();
      const video = mediaInfo.video;
      const rotation: number = (video.rotation % 360 + 360) % 360;
      const landscapeOrUnknown: boolean = video.width <= 0 || video.height <= 0 || video.width >= video.height;
      this.model.seekPreviewRotation = 0;
      if (rotation === 180 || ((rotation === 90 || rotation === 270) && landscapeOrUnknown)) {
        this.model.seekPreviewRotation = rotation;
      } else if (rotation === 0 && video.height > video.width) {
        this.model.seekPreviewRotation = 90;
      }
      return mediaInfo.elementaryStream === true;
    } catch (error) {
      Logger.info(TAG, 'Seek preview rotation unavailable: ' + JSON.stringify(error));
      this.model.seekPreviewRotation = 0;
      return false;
    }
  }

  private async fetchSystemFrame(source: string, generation: number, fd: number, size: number,
    targetUs: number, width: number, height: number): Promise<PixelMap | undefined> {
    const generator: media.AVImageGenerator = await media.createAVImageGenerator();
    try {
      if (!this.isCurrent(source, generation)) {
        return undefined;
      }
      generator.fdSrc = { fd: fd, offset: Const.DEFAULT_VALUE, length: size };
      const frame: PixelMap = await generator.fetchFrameByTime(targetUs,
        media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST_SYNC, { width: width, height: height });
      if (frame === undefined || frame === null) {
        throw new Error('Image generator returned an empty preview frame');
      }
      return frame;
    } finally {
      try {
        await generator.release();
      } catch (error) {
        Logger.error(TAG, 'Release image generator failed: ' + JSON.stringify(error));
      }
    }
  }

  private async fetchNativeFrame(fd: number, size: number, targetUs: number, width: number,
    height: number): Promise<PixelMap> {
    const request: Promise<NativeSeekPreview | undefined> =
      player.fetchSeekPreview(fd, Const.DEFAULT_VALUE, size, targetUs, width, height);
    const frame: NativeSeekPreview | undefined = await request;
    if (frame === undefined) {
      throw new Error('Native decoder returned an empty preview frame');
    }
    return await image.createPixelMap(frame.rgba, {
      size: { width: frame.width, height: frame.height },
      srcPixelFormat: image.PixelMapFormat.RGBA_8888,
      pixelFormat: image.PixelMapFormat.RGBA_8888,
      editable: false
    });
  }

  private releaseFrame(frame: PixelMap): void {
    frame.release((error) => {
      if (error !== undefined) {
        Logger.error(TAG, 'Release seek preview frame failed: ' + JSON.stringify(error));
      }
    });
  }
}
