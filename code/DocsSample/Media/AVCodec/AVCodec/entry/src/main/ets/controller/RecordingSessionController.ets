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

import { common } from '@kit.AbilityKit';
import type { BusinessError } from '@kit.BasicServicesKit';
import recorder from 'librecorder.so';
import type { RecorderDiagnostics } from 'librecorder.so';
import { CameraDataModel } from '../model/CameraDataModel';
import { RecordingHistoryModel, RecordingSegmentInfo } from '../model/RecordingHistoryModel';
import Logger from '../common/utils/Logger';
import { MediaTaskCoordinator, MediaTaskLease } from '../model/MediaTaskCoordinator';
import { MediaPendingSession, MediaSessionStore, PendingRecordingHistory } from '../model/MediaSessionStore';
import { RecordingClock } from '../model/RecordingClock';
import { RecordingMetadataReader } from './RecordingMetadataReader';
import { RecordingOutputCheck } from '../model/RecordingOutputValidation';
import { RecordingFileCloser } from './RecordingFileCloser';
import { RecorderOutputController } from './RecorderOutputController';
import type { CameraCleanupFailure, CameraCleanupResult } from './CameraSessionController';

export interface RecordingResultInfo {
  sessionId: string;
  recordedAt: number;
  durationSeconds: number;
  title: string;
  primaryUri: string;
  secondaryUri: string;
  complete: boolean;
  validation?: RecordingOutputCheck[];
  segments?: RecordingSegmentInfo[];
  historySaved?: boolean;
  cleanupPending?: boolean;
  cameraCleanupPending?: boolean;
  cameraReleaseSessionId?: string;
}

interface RecordingReleaseStatus {
  nativeReleased: boolean;
  primaryClosed: boolean;
  secondaryClosed: boolean;
  cameraReleased: boolean;
  cameraReleaseTask?: Promise<boolean>;
}

const CAMERA_RELEASE_NOTICE_MS: number = 5000;

export enum RecordingPhase { PREPARING, READY, RECORDING, PAUSED, FINALIZING, FINISHED, FAILED }

export class RecordingSessionController {
  public phase: RecordingPhase = RecordingPhase.PREPARING;
  public previewCleanupFailed: boolean = false;
  public nativeReleaseUnconfirmed: boolean = false;
  public cameraStopUnconfirmed: boolean = false;
  private sessionId: string = '';
  private clock: RecordingClock = new RecordingClock();
  private pauseTask: Promise<boolean> | undefined = undefined;
  private finishTask: Promise<RecordingResultInfo | undefined> | undefined = undefined;
  private lease: MediaTaskLease | undefined = undefined;
  private startAttempted: boolean = false;
  private cameraFailed: boolean = false;

  constructor() {
    this.sessionId = recorder.getDiagnostics().sessionId;
    const active: MediaTaskLease | undefined = MediaTaskCoordinator.current();
    if (active?.kind === 'recording') { this.lease = active; }
  }

  mark(stage: string, result: string = 'ok'): void {
    if (stage === 'camera.failed') { this.cameraFailed = true; }
    recorder.markStage(this.sessionId, stage, result);
  }
  ready(): void { if (this.phase === RecordingPhase.PREPARING) { this.phase = RecordingPhase.READY; } }
  bindCameraInput(): void {
    if (!recorder.bindCameraInput(this.sessionId)) {
      throw new Error('Recording input is no longer available');
    }
  }
  start(): boolean {
    if (this.phase !== RecordingPhase.READY) { return false; }
    this.startAttempted = true;
    if (!recorder.startNative()) { return false; }
    this.clock.start();
    this.phase = RecordingPhase.RECORDING;
    if (this.lease !== undefined) { MediaTaskCoordinator.running(this.lease); }
    return true;
  }

  finish(context: common.UIAbilityContext, data: CameraDataModel, stopCamera: () => Promise<void>,
    releaseCamera: () => Promise<CameraCleanupResult>,
    onCameraReleaseWait: () => void = (): void => {}): Promise<RecordingResultInfo | undefined> {
    if (this.finishTask === undefined) {
      this.phase = RecordingPhase.FINALIZING;
      if (this.lease !== undefined) { MediaTaskCoordinator.cancelling(this.lease); }
      this.finishTask = this.finalize(context, data, stopCamera, releaseCamera, onCameraReleaseWait);
    }
    return this.finishTask;
  }

  elapsedSeconds(): number { return this.clock.seconds(); }

  setPaused(paused: boolean): Promise<boolean> {
    if (this.pauseTask !== undefined) { return this.pauseTask; }
    if (this.phase !== RecordingPhase.RECORDING && this.phase !== RecordingPhase.PAUSED) {
      return Promise.resolve(false);
    }
    this.pauseTask = this.changePause(paused);
    void this.pauseTask.finally((): void => { this.pauseTask = undefined; });
    return this.pauseTask;
  }

  private async changePause(paused: boolean): Promise<boolean> {
    try {
      const response = await recorder.setPaused(this.sessionId, paused);
      if (response.code !== 0) { return false; }
      this.clock.pause(paused);
      if (this.phase !== RecordingPhase.FINALIZING) {
        this.phase = paused ? RecordingPhase.PAUSED : RecordingPhase.RECORDING;
      }
      return true;
    } catch (error) {
      Logger.warn('RecordingSession', 'Pause failed: ' + JSON.stringify(error));
      return false;
    }
  }

  private async closeFile(fd: number): Promise<boolean> {
    const closed: boolean = await RecordingFileCloser.close(fd);
    if (!closed) { this.mark('files.close_failed', 'close_failed'); }
    return closed;
  }

  private async stopCameraBeforeRelease(stopCamera: () => Promise<void>,
    releaseCamera: () => Promise<CameraCleanupResult>, onCameraReleaseWait: () => void): Promise<boolean | undefined> {
    try {
      await stopCamera();
      return undefined;
    } catch (error) {
      const code: number = (error as BusinessError)?.code ?? -1;
      this.mark('camera.failed', `stop_failed,code=${code}`);
      const cleanup = this.releaseCamera(releaseCamera);
      await this.waitForCameraRelease(cleanup, onCameraReleaseWait);
      const cameraCleanup: CameraCleanupResult = await cleanup;
      const cameraReleased: boolean = this.recordCameraCleanup(cameraCleanup);
      if (!cameraCleanup.feedStopped) {
        this.mark('camera.feed_stop_unconfirmed', 'release_failed');
        this.cameraStopUnconfirmed = true;
        this.phase = RecordingPhase.FAILED;
        // 相机仍可能使用编码器或Receiver的输入窗口，同时保留Native会话、输出fd和租约。
        throw new Error('Camera feed stop was not confirmed');
      }
      return cameraReleased;
    }
  }

  private async releaseRecording(data: CameraDataModel, stopCamera: () => Promise<void>,
    releaseCamera: () => Promise<CameraCleanupResult>, onCameraReleaseWait: () => void):
    Promise<RecordingReleaseStatus> {
    const fallbackReleased: boolean | undefined =
      await this.stopCameraBeforeRelease(stopCamera, releaseCamera, onCameraReleaseWait);
    const released: RecordingReleaseStatus = await this.releaseNativeAndFiles(data);
    if (fallbackReleased !== undefined) {
      released.cameraReleased = fallbackReleased;
      return released;
    }
    const cleanup = this.releaseCamera(releaseCamera).then((result: CameraCleanupResult): boolean =>
      this.recordCameraCleanup(result));
    const complete: boolean | undefined = await this.waitForCameraRelease(cleanup, onCameraReleaseWait);
    if (complete !== undefined || !released.nativeReleased || !released.primaryClosed || !released.secondaryClosed ||
      !this.startAttempted) {
      released.cameraReleased = complete ?? await cleanup;
    } else {
      // 输出已关闭，可以返回结果；租约随在途的相机释放任务保留。
      released.cameraReleaseTask = cleanup;
    }
    return released;
  }

  private async releaseNativeAndFiles(data: CameraDataModel): Promise<RecordingReleaseStatus> {
    // StopStart失败或异步任务提交失败时，仍需尝试执行会等待资源释放的StopEnd。
    try {
      await recorder.stopBeginNative();
    } catch (error) {
      Logger.warn('RecordingSession', 'Stop begin failed: ' + JSON.stringify(error));
    }
    try {
      await recorder.stopEndNative();
    } catch (error) {
      Logger.warn('RecordingSession', 'Stop end failed: ' + JSON.stringify(error));
    }
    const released: RecordingReleaseStatus = {
      nativeReleased: false,
      primaryClosed: false,
      secondaryClosed: false,
      cameraReleased: false
    };
    const finalSnapshot: RecorderDiagnostics = recorder.getDiagnostics();
    released.nativeReleased = finalSnapshot.sessionId === this.sessionId &&
      finalSnapshot.timeline.some((event): boolean => event.stage === 'native.released');
    // Native仍可能使用fd时保留文件，避免后台写入被复用的描述符。
    if (released.nativeReleased) {
      released.primaryClosed = await this.closeFile(data.outputfd);
      released.secondaryClosed = await this.closeFile(data.secondaryOutputfd);
      if (released.primaryClosed) { data.outputfd = -1; }
      if (released.secondaryClosed) { data.secondaryOutputfd = -1; }
      if (released.primaryClosed && released.secondaryClosed) { this.mark('files.closed'); }
    }
    return released;
  }

  private async releaseCamera(release: () => Promise<CameraCleanupResult>): Promise<CameraCleanupResult> {
    try {
      return await release();
    } catch (error) {
      const code: number = (error as BusinessError)?.code ?? -1;
      return { feedStopped: false, failures: [{ stage: 'release', code: code, releaseUnconfirmed: true }] };
    }
  }

  private async waitForCameraRelease<T>(task: Promise<T>, onWait: () => void): Promise<T | undefined> {
    let timer: number = -1;
    const timeout = new Promise<undefined>((resolve: (value: undefined) => void): void => {
      timer = setTimeout((): void => {
        this.mark('camera.release_timeout', 'pending');
        onWait();
        resolve(undefined);
      }, CAMERA_RELEASE_NOTICE_MS);
    });
    try {
      return await Promise.race<T | undefined>([task, timeout]);
    } finally {
      clearTimeout(timer);
    }
  }

  private recordCameraCleanup(cleanup: CameraCleanupResult): boolean {
    for (const failure of cleanup.failures) {
      this.mark(`camera.cleanup.${failure.stage}`, `code=${failure.code}`);
    }
    const released: boolean = cleanup.feedStopped && !cleanup.failures.some(
      (failure: CameraCleanupFailure): boolean => failure.releaseUnconfirmed);
    this.mark(released ? 'camera.released' : 'camera.release_unconfirmed', released ? 'ok' : 'release_failed');
    return released;
  }

  private async finalize(context: common.UIAbilityContext, data: CameraDataModel,
    stopCamera: () => Promise<void>, releaseCamera: () => Promise<CameraCleanupResult>,
    onCameraReleaseWait: () => void): Promise<RecordingResultInfo | undefined> {
    if (this.pauseTask !== undefined) { await this.pauseTask; }
    const duration: number = this.elapsedSeconds();
    this.mark('stop.requested');
    const released: RecordingReleaseStatus =
      await this.releaseRecording(data, stopCamera, releaseCamera, onCameraReleaseWait);
    if (!released.nativeReleased) {
      this.nativeReleaseUnconfirmed = true;
      this.phase = RecordingPhase.FAILED;
      throw new Error('Native recorder release was not confirmed');
    }
    const primaryClosed: boolean = released.primaryClosed;
    const secondaryClosed: boolean = released.secondaryClosed;
    const diagnostics = recorder.getDiagnostics();
    const cancelled: boolean = !this.startAttempted && !this.cameraFailed && diagnostics.primary.frames === 0 &&
      diagnostics.secondary.frames === 0 && diagnostics.failure.stage.length === 0 && primaryClosed &&
        secondaryClosed && released.cameraReleased;
    const canReleaseLease: boolean = primaryClosed && secondaryClosed && released.cameraReleased;
    if (cancelled) {
      this.previewCleanupFailed = !await RecorderOutputController.discardUnstarted(context, data);
      if (this.lease !== undefined) {
        MediaTaskCoordinator.release(this.lease);
        await this.finishHistoryJournal(context, this.lease.id);
      }
      this.phase = RecordingPhase.FINISHED;
      return undefined;
    }
    const result: RecordingResultInfo = {
      sessionId: diagnostics.sessionId, recordedAt: Date.now(), durationSeconds: duration,
      cleanupPending: !primaryClosed || !secondaryClosed,
      cameraCleanupPending: !released.cameraReleased,
      cameraReleaseSessionId: released.cameraReleaseTask === undefined ? undefined : this.sessionId,
      title: data.outputTitle,
      primaryUri: diagnostics.primary.fileBytes > 0 && diagnostics.primary.frames > 0 ? data.outputUri : '',
      secondaryUri: diagnostics.secondary.fileBytes > 0 && diagnostics.secondary.frames > 0 ? data.secondaryOutputUri : '',
      complete: !this.cameraFailed && primaryClosed && secondaryClosed && diagnostics.primary.frames > 0 &&
        (!data.enableDualOutput || diagnostics.secondary.frames > 0) &&
        diagnostics.failure.stage.length === 0 &&
        (diagnostics.endReason.length === 0 || diagnostics.endReason === 'user_stop')
    };
    try {
      await this.validateAndSave(context, data, result, released, diagnostics, canReleaseLease);
      return result;
    } finally {
      await this.finishRecordingJournal(context, released, canReleaseLease, result.historySaved === true);
    }
  }

  private async finishRecordingJournal(context: common.UIAbilityContext, released: RecordingReleaseStatus,
    canReleaseLease: boolean, historySaved: boolean): Promise<void> {
    const lease: MediaTaskLease | undefined = this.lease;
    if (lease === undefined) { return; }
    if (released.cameraReleaseTask !== undefined) {
      void released.cameraReleaseTask.then(async (confirmed: boolean): Promise<void> => {
        if (!confirmed) { return; }
        MediaTaskCoordinator.release(lease);
        if (historySaved) { await this.finishHistoryJournal(context, lease.id); }
      }).catch((_error: Error): void => Logger.warn('RecordingSession', 'Finish deferred camera release failed'));
    } else if (canReleaseLease && historySaved) {
      await this.finishHistoryJournal(context, lease.id);
    }
  }

  private async stageHistoryJournal(context: common.UIAbilityContext, result: RecordingResultInfo,
    groupId: string): Promise<void> {
    const lease: MediaTaskLease | undefined = this.lease;
    if (lease === undefined) {
      return;
    }
    const pending: MediaPendingSession = { id: lease.id, operation: 'recording', startedAt: lease.startedAt };
    const history: PendingRecordingHistory = {
      groupId: groupId,
      entry: {
        sessionId: result.sessionId,
        uri: result.primaryUri,
        secondaryUri: result.secondaryUri,
        title: result.title,
        recordedAt: result.recordedAt,
        durationSeconds: result.durationSeconds,
        complete: result.complete,
        validation: result.validation
      }
    };
    try {
      await MediaSessionStore.stageRecordingHistory(context, pending, history);
    } catch (_error) {
      Logger.warn('RecordingSession', 'Save recording history recovery entry failed');
    }
  }

  private async finishHistoryJournal(context: common.UIAbilityContext, id: string): Promise<void> {
    await MediaSessionStore.finish(context, id).catch((_error: Error): void => {
      Logger.warn('RecordingSession', 'Clear recording history recovery entry failed');
    });
  }

  private async validateAndSave(context: common.UIAbilityContext, data: CameraDataModel, result: RecordingResultInfo,
    released: RecordingReleaseStatus, diagnostics: RecorderDiagnostics, canReleaseLease: boolean): Promise<void> {
    const recoverable: boolean = canReleaseLease || released.cameraReleaseTask !== undefined;
    if (recoverable) {
      await this.stageHistoryJournal(context, result, data.recordingGroupId);
    }
    try {
      await this.validateOutputs(data, result, released, diagnostics);
      if (recoverable) {
        // 补齐逐路校验。同一会话的早期记录可在校验尚未结束时找回文件。
        await this.stageHistoryJournal(context, result, data.recordingGroupId);
      }
      this.phase = result.complete ? RecordingPhase.FINISHED : RecordingPhase.FAILED;
      await this.saveHistory(context, data.recordingGroupId, result);
    } finally {
      if (canReleaseLease && this.lease !== undefined) {
        // 恢复流程会跳过持有租约的会话，避免抢先读到未补齐校验的记录。
        MediaTaskCoordinator.release(this.lease);
      }
    }
  }

  private async validateOutputs(data: CameraDataModel, result: RecordingResultInfo,
    released: RecordingReleaseStatus, diagnostics: RecorderDiagnostics): Promise<void> {
    result.validation = [await RecordingMetadataReader.validate(data.outputUri, false, {
      width: diagnostics.primary.width, height: diagnostics.primary.height, hasAudio: data.recordAudio,
      durationMs: result.durationSeconds * 1000,
      fileBytes: diagnostics.primary.fileBytes
    }, released.primaryClosed)];
    if (data.enableDualOutput) {
      result.validation.push(await RecordingMetadataReader.validate(data.secondaryOutputUri, true, {
        width: diagnostics.secondary.width, height: diagnostics.secondary.height, hasAudio: data.recordAudio,
        durationMs: result.durationSeconds * 1000,
        fileBytes: diagnostics.secondary.fileBytes
      }, released.secondaryClosed));
    }
  }

  private async saveHistory(context: common.UIAbilityContext, groupId: string, result: RecordingResultInfo):
    Promise<void> {
    try {
      const history = new RecordingHistoryModel();
      await history.load(context);
      result.historySaved = await history.add(result.primaryUri, result.title, result.secondaryUri,
        result.recordedAt, result.durationSeconds, result.sessionId, result.complete, groupId, result.validation);
      if (!result.historySaved) { this.mark('history.save_failed', 'save_failed'); }
    } catch (error) {
      result.historySaved = false;
      this.mark('history.save_failed', 'save_failed');
      Logger.warn('RecordingSession', 'History persistence failed: ' + JSON.stringify(error));
    }
  }
}
