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

import { camera } from '@kit.CameraKit';
import { colorSpaceManager } from '@kit.ArkGraphics2D';
import type { BusinessError } from '@kit.BasicServicesKit';
import { CameraDataModel } from '../model/CameraDataModel';
import {
  bufferProfileCameraCheck, encoderProfileCameraCheck, previewProfileCameraCheck
} from '../common/utils/CameraCheck';
import { LocalizedText } from '../common/LocalizedText';
import { CommonConstants as Const } from '../common/CommonConstants';
import Logger from '../common/utils/Logger';

export interface CameraCleanupFailure {
  stage: string;
  code: number;
  releaseUnconfirmed: boolean;
}

export interface CameraCleanupResult {
  feedStopped: boolean;
  failures: CameraCleanupFailure[];
}

export class CameraSessionController {
  private input: camera.CameraInput | undefined = undefined;
  private preview: camera.PreviewOutput | undefined = undefined;
  private output: camera.VideoOutput | undefined = undefined;
  private bufferOutput: camera.PreviewOutput | undefined = undefined;
  private bufferMode: boolean = false;
  private session: camera.VideoSession | undefined = undefined;
  private preparing: Promise<void> | undefined = undefined;
  private starting: Promise<void> | undefined = undefined;
  private releasing: Promise<CameraCleanupResult> | undefined = undefined;
  private closing: boolean = false;
  private feedMayBeActive: boolean = false;

  prepare(ui: UIContext, data: CameraDataModel, previewOutputId: string): Promise<void> {
    if (this.closing) { return Promise.reject(new Error('Camera is closing')); }
    if (this.preparing === undefined) { this.preparing = this.configure(ui, data, previewOutputId); }
    return this.preparing;
  }

  private async configure(ui: UIContext, data: CameraDataModel, previewOutputId: string): Promise<void> {
    this.bufferMode = data.bufferInput;
    const manager = camera.getCameraManager(ui.getHostContext());
    const devices: camera.CameraDevice[] = manager.getSupportedCameras();
    if (devices.length === 0 || manager.getSupportedSceneModes(devices[0]).indexOf(camera.SceneMode.NORMAL_VIDEO) < 0) {
      throw new Error('Video camera unavailable');
    }
    const preview = previewProfileCameraCheck(manager, data);
    if (preview === undefined) { throw new Error('Camera preview profile unavailable'); }
    if (data.bufferInput) {
      const profile: camera.Profile | undefined = bufferProfileCameraCheck(manager, data);
      if (profile === undefined) {
        throw new Error(LocalizedText.get($r('app.string.recorder_buffer_profile_unavailable')));
      }
      this.bufferOutput = manager.createPreviewOutput(profile, data.outputId);
    } else {
      const encoding = encoderProfileCameraCheck(manager, data);
      if (encoding === undefined) { throw new Error('Camera video profile unavailable'); }
      this.output = manager.createVideoOutput(encoding, data.outputId);
    }
    this.preview = manager.createPreviewOutput(preview, previewOutputId);
    this.input = manager.createCameraInput(devices[0]);
    await this.input.open();
    if (this.closing) { return; }
    this.session = manager.createSession(camera.SceneMode.NORMAL_VIDEO) as camera.VideoSession;
    this.session.beginConfig();
    this.session.addInput(this.input);
    this.session.addOutput(this.preview);
    if (this.bufferOutput !== undefined) {
      if (!this.session.canAddOutput(this.bufferOutput)) {
        throw new Error(LocalizedText.get($r('app.string.recorder_buffer_combination_unavailable')));
      }
      this.session.addOutput(this.bufferOutput);
    } else if (this.output !== undefined) { this.session.addOutput(this.output); }
    const stabilization = data.videoStabilizationMode === Const.VIDEO_STABILIZATION_DISABLED ?
      camera.VideoStabilizationMode.OFF : camera.VideoStabilizationMode.AUTO;
    try {
      if (this.session.isVideoStabilizationModeSupported(stabilization)) {
        this.session.setVideoStabilizationMode(stabilization);
      }
    } catch (_error) { Logger.warn('RecorderCamera', 'Optional stabilization is unavailable'); }
    const color = data.isHDRVivid ? colorSpaceManager.ColorSpace.BT2020_HLG_LIMIT :
      colorSpaceManager.ColorSpace.BT709_LIMIT;
    if (this.session.getSupportedColorSpaces().indexOf(color) < 0) {
      throw new Error(LocalizedText.get($r('app.string.recorder_color_unavailable')));
    }
    this.session.setColorSpace(color);
    await this.session.commitConfig();
    if (this.session.getActiveColorSpace() !== color) {
      throw new Error(LocalizedText.get($r('app.string.recorder_color_unavailable')));
    }
    if (this.bufferOutput !== undefined) {
      const ranges: camera.FrameRateRange[] = this.bufferOutput.getSupportedFrameRates();
      if (!ranges.some((range: camera.FrameRateRange): boolean =>
        range.min <= Const.RECORDER_BUFFER_FRAME_RATE && range.max >= Const.RECORDER_BUFFER_FRAME_RATE)) {
        throw new Error(LocalizedText.get($r('app.string.recorder_buffer_profile_unavailable')));
      }
      this.bufferOutput.setFrameRate(Const.RECORDER_BUFFER_FRAME_RATE, Const.RECORDER_BUFFER_FRAME_RATE);
    }
    if (!this.closing) {
      // Buffer模式在会话启动时就开始向Native Receiver供帧。
      this.feedMayBeActive = this.bufferMode;
      await this.session.start();
    }
  }

  start(): Promise<void> {
    if (this.bufferMode && this.session !== undefined && !this.closing) {
      // session.start已启动两条预览流；Native start后才消费Receiver中的帧。
      return Promise.resolve();
    }
    if (this.output === undefined || this.closing) { return Promise.reject(new Error('Camera is not ready')); }
    this.feedMayBeActive = true;
    this.starting = this.output.start();
    return this.starting;
  }

  async stop(onFrameEnd: () => void): Promise<boolean> {
    this.closing = true;
    if (this.preparing !== undefined) { try { await this.preparing; } catch (_error) {} }
    if (this.starting !== undefined) { try { await this.starting; } catch (_error) {} }
    if (this.bufferMode) {
      await this.stopSession();
      return false;
    }
    if (this.output !== undefined && this.feedMayBeActive) {
      let listening: boolean = false;
      try {
        this.output.on('frameEnd', (): void => onFrameEnd());
        listening = true;
      } catch (_error) { Logger.warn('RecorderCamera', 'Camera frameEnd listener is unavailable'); }
      try {
        await this.output.stop();
      } catch (error) {
        const failure: BusinessError = error as BusinessError;
        Logger.warn('RecorderCamera', `Camera video output stop failed, code=${failure?.code ?? 'unknown'}`);
        // 输出停止失败时先停整个相机会话，不能让它继续向即将收尾的编码输入窗口写入。
        try {
          await this.stopSession();
        } catch (fallbackError) {
          const fallbackFailure: BusinessError = fallbackError as BusinessError;
          Logger.warn('RecorderCamera',
            `Camera session stop failed after output stop failure, code=${fallbackFailure?.code ?? 'unknown'}`);
        }
        throw error as Error;
      }
      this.feedMayBeActive = false;
      return listening;
    }
    return false;
  }

  private async stopSession(): Promise<void> {
    if (this.session !== undefined) {
      await this.session.stop();
      this.feedMayBeActive = false;
    }
  }

  zoom(scale: number): void {
    if (this.session === undefined || this.closing) { return; }
    try {
      const range: number[] = this.session.getZoomRatioRange();
      if (range.length < 2) { return; }
      this.session.setZoomRatio(Math.max(range[0], Math.min(range[1], scale)));
    } catch (_error) { Logger.warn('RecorderCamera', 'Camera zoom is unavailable'); }
  }
  zoomRatio(): number {
    try { return this.session?.getZoomRatio() ?? 1; } catch (_error) { return 1; }
  }

  release(): Promise<CameraCleanupResult> {
    this.closing = true;
    if (this.releasing === undefined) { this.releasing = this.cleanup(); }
    return this.releasing;
  }

  private async cleanup(): Promise<CameraCleanupResult> {
    // 页面在准备或启动期间退出时，等待在途操作结束后再释放它创建的对象。
    if (this.preparing !== undefined) { try { await this.preparing; } catch (_error) {} }
    if (this.starting !== undefined) { try { await this.starting; } catch (_error) {} }
    const failures: CameraCleanupFailure[] = [];
    await this.cleanupStep(failures, 'session.stop', false, (): Promise<void> => this.stopSession());
    await this.cleanupStep(failures, 'input.close', true, async (): Promise<void> => {
      await this.input?.close();
      this.input = undefined;
    });
    await this.cleanupStep(failures, 'preview.release', true, async (): Promise<void> => {
      await this.preview?.release();
      this.preview = undefined;
    });
    await this.cleanupStep(failures, 'output.off', false, async (): Promise<void> => {
      this.output?.off('frameEnd');
    });
    await this.cleanupStep(failures, 'output.release', true, async (): Promise<void> => {
      if (this.output !== undefined) {
        await this.output.release();
        this.output = undefined;
        this.feedMayBeActive = false;
      }
    });
    await this.cleanupStep(failures, 'buffer.release', true, async (): Promise<void> => {
      if (this.bufferOutput !== undefined) {
        await this.bufferOutput.release();
        this.bufferOutput = undefined;
        this.feedMayBeActive = false;
      }
    });
    await this.cleanupStep(failures, 'session.release', true, async (): Promise<void> => {
      if (this.session !== undefined) {
        await this.session.release();
        this.session = undefined;
        this.feedMayBeActive = false;
      }
    });
    return { feedStopped: !this.feedMayBeActive, failures: failures };
  }

  private async cleanupStep(failures: CameraCleanupFailure[], stage: string, releaseUnconfirmed: boolean,
    action: () => Promise<void>): Promise<void> {
    try {
      await action();
    } catch (error) {
      const code: number = (error as BusinessError)?.code ?? -1;
      failures.push({ stage: stage, code: code, releaseUnconfirmed: releaseUnconfirmed });
      Logger.warn('RecorderCamera', `Camera cleanup failed, stage=${stage}, code=${code}`);
    }
  }
}
