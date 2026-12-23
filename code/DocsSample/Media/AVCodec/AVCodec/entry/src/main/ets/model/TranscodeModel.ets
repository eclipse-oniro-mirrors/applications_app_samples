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
import { UIContext } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, statfs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import player from 'libplayer.so';
import recorder from 'librecorder.so';
import transcoder, { TranscodeRequest, TranscodeStatus, TranscodeWatermark } from 'libtranscoder.so';
import { WatermarkRenderer } from './WatermarkRenderer';
import { LocalizedText } from '../common/LocalizedText';
import Logger from '../common/utils/Logger';
import { TranscodeExecutionController, TranscodeQueueOutput } from '../controller/TranscodeExecutionController';
import { TranscodeExportController } from '../controller/TranscodeExportController';
import { TranscodeFileCloser } from '../controller/TranscodeFileCloser';
import { TranscodeHistoryController } from '../controller/TranscodeHistoryController';
import { TranscodePreviewController } from '../controller/TranscodePreviewController';
import { TranscodeQueueRunner, TranscodeQueueHost, TranscodeQueueResult } from '../controller/TranscodeQueueRunner';
import { getPlaybackTitle } from './PlaybackHistoryModel';
import { MediaFileActivity } from './MediaFileActivity';
import { MediaPartialCleanup } from './MediaRecoveryFiles';
import { TranscodeFilesModel, TranscodeHistoryEntry, TranscodeHistoryFiles }
  from './TranscodeFilesModel';
import { MediaTaskCoordinator, MediaTaskLease } from './MediaTaskCoordinator';
import { TranscodeQueueStore, TranscodeQueueSnapshot } from './TranscodeQueueStore';
import { TranscodeQueueModel, TranscodeQueueItem, TranscodeQueueSettings } from './TranscodeQueueModel';
import { TranscodeSourcePicker } from './TranscodeSourcePicker';
import { TranscodeAudioMode, TranscodeQualityModel, TranscodeQualitySnapshot } from './TranscodeQualityModel';
import { TranscodeTaskSnapshot } from './TranscodeTaskSnapshot';
import { idleTranscodeStatus } from './TranscodeStatusModel';
import type { TranscodeExecutionResult } from '../controller/TranscodeExecutionContext';

@Observed
export class TranscodeModel {
  public quality: TranscodeQualityModel = new TranscodeQualityModel();
  public previewState: TranscodePreviewController = new TranscodePreviewController();
  get previewImage(): image.PixelMap | undefined { return this.previewState.processed; }
  public previewing: boolean = false;
  public previewConfiguration: string = '';
  public queue: TranscodeQueueModel = new TranscodeQueueModel();
  public queueRunning: boolean = false;
  public queueAdditionNotice: string = '';
  public exports: TranscodeExportController = new TranscodeExportController();
  private queueRunner: TranscodeQueueRunner = new TranscodeQueueRunner();
  public sourceUri: string = '';
  public sourceTitle: string = '';
  public codecIndex: number = 0;
  public modeIndex: number = 0;
  public sizeIndex: number = 0;
  public bitrateIndex: number = 2;
  public grayscale: boolean = false;
  public rotation: number = 0;
  public watermarkText: string = '';
  private watermarkCacheText: string = '';
  private watermarkCache: TranscodeWatermark | undefined = undefined;
  public resizeMode: number = 0;
  public encoderCategory: number = 0;
  public audioMode: number = 0;
  public audioTrack: number = 0;
  public rangeEnabled: boolean = false;
  public rangeStart: string = '0';
  public rangeEnd: string = '';
  public inspecting: boolean = false;
  public analysis: TranscodeStatus = idleTranscodeStatus();
  public analysisSizeEstimate: number = -1;
  public availableBytes: number = -1;
  public historyState: TranscodeHistoryController = new TranscodeHistoryController();
  get history(): TranscodeHistoryEntry[] { return this.historyState.entries; }
  get historyHasMore(): boolean { return this.historyState.hasMore; }
  get historyLoading(): boolean { return this.historyState.loading; }
  get storageBytes(): number { return this.historyState.storageBytes; }
  private inspectionSequence: number = 0;
  private historyOpenSequence: number = 0;
  private activeEntry: TranscodeHistoryEntry | undefined = undefined;
  public busy: boolean = false;
  public picking: boolean = false;
  public exporting: boolean = false;
  public cancelRequested: boolean = false;
  public finalizing: boolean = false;
  public resultPath: string = '';
  get pendingPublication(): TranscodeHistoryEntry | undefined {
    return this.activeEntry?.publicationPending === true ? this.activeEntry : undefined;
  }
  public resultSourceUri: string = '';
  public notice: string = '';
  public status: TranscodeStatus = idleTranscodeStatus();
  private execution: TranscodeExecutionController = new TranscodeExecutionController();
  private disposed: boolean = false;
  public queueReady: boolean = false;
  public queueLoading: boolean = false;
  private queueRestoreTask: Promise<boolean> | undefined = undefined;
  private queueEditTask: Promise<void> = Promise.resolve();
  private pageRevision: number = 0;

  activate(): void {
    this.pageRevision++;
    this.queueRestoreTask = undefined;
    this.queueLoading = false;
    this.disposed = false;
    this.inspecting = false;
    this.historyState.activate();
  }

  setRangeStart(value: string): void { this.rangeStart = value; this.clearPreview(); this.updateSizeEstimate(); }
  setRangeEnd(value: string): void { this.rangeEnd = value; this.clearPreview(); this.updateSizeEstimate(); }

  setRangeEnabled(enabled: boolean): void {
    this.rangeEnabled = enabled && this.modeIndex !== 1;
    this.clearPreview();
    this.updateSizeEstimate();
  }

  isRangeValid(): boolean { return this.validRange(this.analysis.durationUs); }

  private updateSizeEstimate(request?: TranscodeRequest): void {
    if (request === undefined && !this.isRangeValid()) { this.analysisSizeEstimate = -1; return; }
    this.estimateRequest(request ?? this.request(0, 0));
  }

  private estimateRequest(request: TranscodeRequest): void {
    const snapshot: TranscodeTaskSnapshot = new TranscodeTaskSnapshot('', request);
    if (!snapshot.validRange(this.analysis.durationUs) || this.analysis.durationUs <= 0) {
      this.analysisSizeEstimate = -1;
      return;
    }
    const durationUs: number = (request.startTimeMs ?? 0) !== 0 || (request.endTimeMs ?? 0) !== 0 ?
      (request.endTimeMs || this.analysis.durationUs / 1000) * 1000 - (request.startTimeMs ?? 0) * 1000 :
      this.analysis.durationUs;
    this.analysisSizeEstimate = durationUs / 1000000 *
      (request.bitrate + (request.audioMode === 2 ? 0 : request.audioMode === 1 ?
        (request.audioBitrate ?? 128000) : 192000)) / 8 * 1.15;
    if (request.remuxOnly) { this.analysisSizeEstimate = -1; }
  }

  private rangeMilliseconds(value: string, allowEmpty: boolean): number {
    const text: string = value.trim();
    if (text.length === 0) { return allowEmpty ? 0 : -1; }
    if (!/^\d+(?:\.\d{1,3})?$/.test(text)) { return -1; }
    const milliseconds: number = Math.round(Number(text) * 1000);
    return Number.isSafeInteger(milliseconds) && milliseconds <= 2147483647 ? milliseconds : -1;
  }

  private validRange(durationUs: number = 0): boolean {
    if (!this.rangeEnabled) { return true; }
    if (this.modeIndex === 1) { return false; }
    const start: number = this.rangeMilliseconds(this.rangeStart, false);
    const end: number = this.rangeMilliseconds(this.rangeEnd, true);
    const durationMs: number = durationUs / 1000;
    if (start < 0 || end < 0 || (this.rangeEnd.trim().length > 0 && end <= start)) { return false; }
    if (durationUs <= 0) { return true; }
    const selectedEnd: number = end === 0 && this.rangeEnd.trim().length === 0 ? durationMs : end;
    return start >= 0 && end >= 0 && selectedEnd > start && selectedEnd <= durationMs;
  }

  async reassociateQueueItem(id: string, ui: UIContext): Promise<void> {
    const revision: number = this.pageRevision;
    if (!await this.restoreQueue(ui) || revision !== this.pageRevision) { return; }
    if (this.busy || this.queueRunning || this.picking || this.exporting || this.inspecting || this.disposed ||
      id === this.queue.activeId) { return; }
    this.picking = true;
    try {
      const uri: string = await TranscodeSourcePicker.select(ui, false);
      if (uri.length > 0 && revision === this.pageRevision && id !== this.queue.activeId) {
        await this.changeQueue(ui, (queue: TranscodeQueueModel): void => {
          queue.reassociate(id, uri, getPlaybackTitle(uri));
        });
      }
    } catch (error) {
      this.notice = LocalizedText.get($r('app.string.transcode_select_failed')) + ' ' + JSON.stringify(error);
    } finally { this.picking = false; }
  }

  setMode(index: number): void {
    if (this.busy || this.queueRunning || index < 0 || index > 2) { return; }
    this.modeIndex = index;
    if (index === 2 && this.quality.filter === 2) { this.quality.filter = 1; }
    if (index === 1) {
      this.rangeEnabled = false;
      this.sizeIndex = 0;
      this.grayscale = false;
      this.resizeMode = 0;
      this.rotation = 0;
      this.watermarkText = '';
      this.quality.filter = 0;
    }
    this.clearPreview();
  }

  setOperation(index: number): void {
    if (this.busy || this.queueRunning) { return; }
    this.quality.operation = index;
    if (index !== 1) { this.quality.remuxAllAudioTracks = false; }
    if (index === 1) { this.quality.encodeAllAudioTracks = false; }
    if (index === 1) {
      this.modeIndex = 0; this.sizeIndex = 0; this.grayscale = false; this.resizeMode = 0;
      this.rotation = 0; this.watermarkText = '';
      this.rangeEnabled = false; this.quality.filter = 0; this.quality.frameRate = 0;
      this.quality.deepValidation = false;
      if (this.audioMode === 1) { this.audioMode = 0; }
    }
    this.clearPreview();
  }

  clearPreview(): void {
    this.previewState.clear();
    this.previewConfiguration = '';
  }

  previewTimeMs(): number {
    const request: TranscodeRequest = this.request(0, 0);
    const start: number = request.startTimeMs ?? 0;
    const end: number = request.endTimeMs || this.analysis.durationUs / 1000;
    const frameRate: number = Number.isFinite(this.analysis.sourceFrameRate) && this.analysis.sourceFrameRate > 0 ?
      this.analysis.sourceFrameRate : 30;
    const lastFrame: number = Math.max(start, end - Math.max(1, 1000 / frameRate));
    return Math.floor(start + (lastFrame - start) * this.previewState.position / 100);
  }

  async preview(ui: UIContext): Promise<void> {
    if (this.busy || this.queueRunning || this.inspecting || this.picking || this.exporting || this.disposed ||
      this.sourceUri.length === 0 || this.modeIndex === 1 || this.quality.operation !== 0) { return; }
    if (!this.validRange(this.analysis.durationUs)) {
      this.notice = LocalizedText.get($r('app.string.transcode_range_invalid')); return;
    }
    if (player.getState() !== player.PlayerState.IDLE || recorder.getDiagnostics().active ||
      !MediaFileActivity.beginTranscode()) {
      this.notice = LocalizedText.get($r('app.string.transcode_resource_busy')); return;
    }
    this.busy = true; this.previewing = true; this.cancelRequested = false;
    this.clearPreview();
    try {
      const request: TranscodeRequest = this.request(0, 0);
      request.previewTimeMs = this.previewTimeMs();
      const configuration: string = this.configuration();
      if (await this.previewState.load(this.sourceUri, request, configuration)) {
        this.previewConfiguration = configuration;
      }
    } catch (error) {
      if (MediaFileActivity.isCleanupUnconfirmed()) { this.markClosePending(); } else {
        this.notice = JSON.stringify(error);
      }
    } finally {
      MediaFileActivity.endTranscode(); this.previewing = false; this.busy = false;
    }
  }

  async chooseSource(ui: UIContext, fromGallery: boolean): Promise<void> {
    if (this.busy || this.queueRunning || this.picking || this.exporting) { return; }
    const context = ui.getHostContext();
    if (context === undefined) { return; }
    this.picking = true;
    try {
      const uri: string = await TranscodeSourcePicker.select(ui, fromGallery);
      if (uri.length > 0 && !this.disposed) {
        this.clearPreview();
        this.sourceUri = uri;
        this.sourceTitle = getPlaybackTitle(uri);
        this.notice = '';
        this.audioTrack = 0;
        this.quality.audioSourceLayout = 0;
        this.rangeEnabled = false;
        this.rangeStart = '0';
        this.rangeEnd = '';
        await this.inspect(ui);
      }
    } catch (error) {
      this.notice = LocalizedText.get($r('app.string.transcode_select_failed')) + ' ' + JSON.stringify(error);
    } finally {
      this.picking = false;
    }
  }

  async start(ui: UIContext): Promise<void> {
    if (this.queueRunning || this.disposed) { return; }
    await this.execute(ui);
  }

  private async execute(ui: UIContext, queueOutput?: TranscodeQueueOutput):
    Promise<TranscodeExecutionResult | undefined> {
    if (this.busy || this.picking || this.exporting || this.inspecting || this.disposed ||
      this.sourceUri.length === 0) {
      return undefined;
    }
    if (!this.validRange()) {
      this.notice = LocalizedText.get($r('app.string.transcode_range_invalid'));
      return undefined;
    }
    const context: common.Context | undefined = ui.getHostContext();
    if (context === undefined) {
      return undefined;
    }
    const pageRevision: number = this.pageRevision;
    const request: TranscodeRequest = this.request(0, 0);
    const snapshot: TranscodeTaskSnapshot = new TranscodeTaskSnapshot(this.configuration(), request);
    this.busy = true;
    this.cancelRequested = false;
    this.finalizing = false;
    try {
      const pending: Promise<TranscodeExecutionResult | undefined> =
        this.execution.run(context, this.sourceUri, this.sourceTitle, snapshot,
          (status: TranscodeStatus): void => {
            if (pageRevision === this.pageRevision) {
              this.analysis = status;
              this.updateSizeEstimate(request);
            }
          }, (status: TranscodeStatus): void => {
            if (pageRevision === this.pageRevision) {
              this.showExecutionProgress(status);
            }
          }, (): void => {
            if (pageRevision === this.pageRevision) {
              this.finalizing = true;
            }
          }, queueOutput);
      if (this.execution.isActive()) {
        this.resetExecutionDisplay();
      }
      const result: TranscodeExecutionResult | undefined = await pending;
      if (result === undefined) {
        if (pageRevision === this.pageRevision) {
          this.notice = LocalizedText.get($r('app.string.transcode_resource_busy'));
        }
        return undefined;
      }
      if (result.closePending) {
        this.queue.paused = true;
      }
      await this.applyExecutionResult(result, pageRevision);
      return result;
    } finally {
      this.busy = false;
    }
  }

  private resetExecutionDisplay(): void {
    this.notice = '';
    this.resultPath = '';
    this.resultSourceUri = '';
    this.activeEntry = undefined;
    this.status = idleTranscodeStatus();
  }

  private showExecutionProgress(status: TranscodeStatus): void {
    this.status = status;
    this.finalizing = this.execution.isFinalizing();
    const active: TranscodeQueueItem | undefined = this.queue.items.find((item: TranscodeQueueItem): boolean =>
      item.id === this.queue.activeId);
    if (active !== undefined) {
      this.queue.update(active.id, 'running', status.progress, active.resultPath);
    }
  }

  private async applyExecutionResult(result: TranscodeExecutionResult, pageRevision: number): Promise<void> {
    if (pageRevision !== this.pageRevision) {
      return;
    }
    this.status = result.status;
    this.resultPath = result.path;
    this.resultSourceUri = result.path.length > 0 ? result.sourceUri : '';
    this.activeEntry = result.entry;
    this.notice = result.notice;
    try {
      await this.refreshHistory(result.directory);
    } catch (_error) {
      if (pageRevision === this.pageRevision) {
        this.notice += ` ${LocalizedText.get($r('app.string.transcode_history_failed'))}`;
      }
    }
  }

  private markClosePending(): void {
    this.status.state = 4;
    this.status.cleanupStage = 'files.close';
    this.status.cleanupCode = -1;
    this.status.detail = LocalizedText.get($r('app.string.transcode_close_unconfirmed'));
    this.notice = this.status.detail;
    this.queue.paused = true;
  }

  cancel(): void {
    if (!this.busy) { return; }
    if (this.previewing) {
      this.clearPreview();
      const lease: MediaTaskLease | undefined = MediaTaskCoordinator.current();
      if (lease?.kind === 'transcode') { MediaTaskCoordinator.cancelling(lease); }
      transcoder.cancel();
    } else if (!this.execution.cancel()) {
      this.finalizing = this.execution.isFinalizing();
      return;
    }
    this.cancelRequested = true;
    this.queue.paused = true;
  }

  async save(ui: UIContext, toGallery: boolean): Promise<void> {
    if (this.busy || this.queueRunning || this.picking || this.exporting || this.resultPath.length === 0) { return; }
    await this.savePaths(ui, [this.resultPath], toGallery);
  }

  async exportCompleted(ui: UIContext, toGallery: boolean): Promise<void> {
    if (this.busy || this.queueRunning || this.picking || this.exporting || this.inspecting) { return; }
    const context: common.Context | undefined = ui.getHostContext();
    if (context === undefined || this.disposed) { return; }
    const revision: number = this.pageRevision;
    const directory: string = context.filesDir + '/transcodes';
    const paths: string[] = [];
    let skipped: number = 0;
    this.exporting = true;
    try {
      for (const item of this.queue.items) {
        if (item.state !== 'completed') { continue; }
        const id: string = this.publicationId(directory, item.resultPath);
        try {
          if (await TranscodeFilesModel.isPublishedVideoAvailable(directory, id)) {
            paths.push(item.resultPath);
          } else {
            skipped++;
          }
        } catch (error) {
          const failure: BusinessError = error as BusinessError;
          Logger.warn('TranscodeQueue', `Check export source failed, code=${failure?.code ?? 'unknown'}`);
          skipped++;
        }
        if (revision !== this.pageRevision) { return; }
      }
      if (paths.length > 0 || skipped > 0) {
        await this.savePaths(ui, paths, toGallery, skipped);
      }
    } finally {
      this.exporting = false;
    }
  }

  private async savePaths(ui: UIContext, paths: string[], toGallery: boolean, skipped: number = 0): Promise<void> {
    const context = ui.getHostContext();
    if (context === undefined) { return; }
    this.exporting = true;
    try {
      await this.exports.save(context, paths, toGallery);
      const summary: string = paths.length > 0 ?
        LocalizedText.get($r('app.string.transcode_export_summary')) : '';
      const unavailable: string = skipped > 0 ?
        LocalizedText.format($r('app.string.transcode_batch_export_unavailable'), skipped.toString()) : '';
      this.notice = `${summary} ${unavailable}`.trim();
    } catch (error) {
      this.notice = LocalizedText.get($r('app.string.transcode_save_failed')) + ' ' + JSON.stringify(error);
    } finally {
      this.exporting = false;
    }
  }

  dispose(): void {
    this.pageRevision++;
    this.disposed = true;
    this.queue.paused = true;
    this.inspectionSequence++;
    this.historyState.dispose();
    this.queue.paused = true;
    this.cancel();
    this.execution.stopPolling();
    this.clearPreview();
  }

  private request(inputFd: number, outputFd: number): TranscodeRequest {
    const request: TranscodeRequest = {
      inputFd: inputFd,
      outputFd: outputFd,
      mime: this.codecIndex === 0 ? 'video/avc' : 'video/hevc',
      bitrate: [2000000, 4000000, 8000000, 16000000][this.bitrateIndex] ?? 8000000,
      longEdge: [0, 1920, 1080, 720][this.sizeIndex] ?? 0,
      useSurfaceInput: this.modeIndex !== 0,
      gpuProcessing: this.modeIndex === 2,
      grayscale: this.grayscale,
      rotation: this.modeIndex === 2 ? this.rotation : 0,
      encoderCategory: this.encoderCategory,
      resizeMode: this.resizeMode,
      audioMode: this.audioMode,
      audioTrack: this.audioTrack,
      deepValidation: this.quality.operation === 0 && this.quality.deepValidation,
      remuxAllAudioTracks: this.quality.remuxAllAudioTracks,
      encodeAllAudioTracks: this.quality.operation === 0 && this.quality.encodeAllAudioTracks,
      audioGainDb: this.audioMode === TranscodeAudioMode.REENCODE ? this.quality.audioGainDb : 0,
      remuxOnly: this.quality.operation === 1,
      codecMode: this.quality.codecMode,
      scalingFilter: this.quality.filter,
      frameRateLimit: [0, 24, 30, 60, 120][this.quality.frameRate] ?? 0,
      bitrateMode: this.quality.bitrateMode,
      keyFrameIntervalMs: [1000, 2000, 3000, 5000][this.quality.keyFrame] ?? 2000,
      audioSampleRate: [0, 44100, 48000][this.quality.audioRate] ?? 0,
      audioChannels: this.quality.audioChannels,
      audioSourceLayout: this.quality.audioSourceLayout,
      audioResampler: this.quality.audioResampler,
      audioBitrate: [64000, 128000, 192000][this.quality.audioBitrate] ?? 128000,
      startTimeMs: this.rangeEnabled ? Math.round(Number(this.rangeStart) * 1000) : 0,
      endTimeMs: this.rangeEnabled && this.rangeEnd.trim().length > 0 ?
        Math.round(Number(this.rangeEnd) * 1000) : 0
    };
    // 没有水印时不传该字段，Native只在字段存在时读取位图。
    const watermark: TranscodeWatermark | undefined = this.watermark();
    if (watermark !== undefined) {
      request.watermark = watermark;
    }
    return request;
  }

  // 同一段文字只绘制一次，估算和进度轮询重复构造请求时复用位图。
  private watermark(): TranscodeWatermark | undefined {
    if (this.modeIndex !== 2 || this.watermarkText.trim().length === 0) {
      return undefined;
    }
    if (this.watermarkCacheText !== this.watermarkText || this.watermarkCache === undefined) {
      this.watermarkCacheText = this.watermarkText;
      this.watermarkCache = WatermarkRenderer.render(this.watermarkText);
    }
    return this.watermarkCache;
  }

  private configuration(): string {
    const mode: string = this.modeIndex === 0 ? 'Buffer' : this.modeIndex === 2 ? 'OpenGL' :
      LocalizedText.get($r('app.string.transcode_window_mode'));
    if (this.quality.operation === 1) {
      return `MP4 remux · audio=${this.audioMode === TranscodeAudioMode.NONE ? 'none' : 'copy'}` +
        ` · track=${this.audioTrack} · allAudio=${this.quality.remuxAllAudioTracks}`;
    }
    return (this.codecIndex === 0 ? 'H.264' : 'H.265') + ' · ' + mode +
      ' · codecMode=' + (this.quality.codecMode === 1 ? 'async' : 'sync') +
      ' · ' + ([2, 4, 8, 16][this.bitrateIndex] ?? 8) + ' Mbps · gray=' + this.grayscale +
      ' · edge=' + [0, 1920, 1080, 720][this.sizeIndex] + ' · resize=' + this.resizeMode +
      ' · audio=' + ['copy', 'AAC-LC', 'none'][this.audioMode] + ' · track=' + this.audioTrack +
      ' · allAudioAac=' + this.quality.encodeAllAudioTracks + ' · gainDb=' + this.quality.audioGainDb +
      ' · deepValidation=' + this.quality.deepValidation + ' · allRemuxAudio=' + this.quality.remuxAllAudioTracks +
      ' · filter=' + ['nearest', 'bilinear', 'area'][this.quality.filter] +
      ' · fpsLimit=' + [0, 24, 30, 60, 120][this.quality.frameRate] +
      ' · rateControl=' + ['VBR', 'CBR'][this.quality.bitrateMode] +
      ' · keyFrameMs=' + [1000, 2000, 3000, 5000][this.quality.keyFrame] +
      ' · audioRate=' + [0, 44100, 48000][this.quality.audioRate] +
      ' · audioChannels=' + this.quality.audioChannels +
      ' · audioSourceLayout=' + ['unspecified', '5.1-side', '5.1-back'][this.quality.audioSourceLayout] +
      ' · resampler=' + ['linear', 'low-pass'][this.quality.audioResampler] +
      ' · audioBitrate=' + [64000, 128000, 192000][this.quality.audioBitrate] +
      (this.rangeEnabled ? ' · range=' + this.rangeStart + '..' + (this.rangeEnd || 'end') + ' s' : '');
  }

  async inspect(ui: UIContext): Promise<void> {
    if (this.busy || this.queueRunning || this.exporting || this.sourceUri.length === 0) { return; }
    if (!MediaFileActivity.beginLaunch()) {
      this.notice = LocalizedText.get($r('app.string.transcode_resource_busy'));
      return;
    }
    const sequence: number = ++this.inspectionSequence;
    this.clearPreview();
    const uri: string = this.sourceUri;
    this.inspecting = true;
    this.analysis = idleTranscodeStatus();
    this.analysisSizeEstimate = -1;
    const request: TranscodeRequest = this.request(0, 0);
    request.startTimeMs = 0;
    request.endTimeMs = 0;
    let file: fileIo.File | undefined = undefined;
    try {
      file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      request.inputFd = file.fd;
      const inspection: Promise<TranscodeStatus> = transcoder.inspect(request);
      const result: TranscodeStatus = await inspection;
      if (result.cleanupUnconfirmed === true) {
        MediaFileActivity.blockUnconfirmedCleanup();
        if (sequence === this.inspectionSequence && !this.disposed) {
          this.analysis = result;
          this.notice = LocalizedText.get($r('app.string.transcode_close_unconfirmed'));
        }
        return;
      }
      const context = ui.getHostContext();
      const available: number = context === undefined ? -1 : await statfs.getFreeSize(context.filesDir);
      if (sequence === this.inspectionSequence && !this.disposed) {
        this.analysis = result;
        this.updateSizeEstimate();
        this.availableBytes = available;
      }
    } catch (error) {
      if (sequence === this.inspectionSequence) {
        this.analysis = idleTranscodeStatus();
        this.analysis.state = 4;
        this.analysis.detail = JSON.stringify(error);
        this.notice = JSON.stringify(error);
      }
    } finally {
      if (file !== undefined) {
        if (!await TranscodeFileCloser.close(file)) { this.markClosePending(); }
      }
      MediaFileActivity.endLaunch();
      if (sequence === this.inspectionSequence) { this.inspecting = false; }
    }
  }

  async loadHistory(ui: UIContext): Promise<void> {
    const context = ui.getHostContext();
    if (context === undefined) { return; }
    try {
      await this.historyState.load(context.filesDir + '/transcodes');
    } catch (error) {
      this.notice = JSON.stringify(error);
    }
  }

  async loadMoreHistory(ui: UIContext): Promise<void> {
    const context = ui.getHostContext();
    if (context === undefined || this.busy || this.queueRunning || this.exporting || this.picking ||
      this.inspecting) { return; }
    try {
      await this.historyState.load(context.filesDir + '/transcodes', true);
    } catch (error) {
      this.notice = JSON.stringify(error);
    }
  }

  private async refreshHistory(directory: string): Promise<void> { await this.historyState.refresh(directory); }

  private queueSettings(): TranscodeQueueSettings {
    return {
      codecIndex: this.codecIndex,
      modeIndex: this.modeIndex,
      sizeIndex: this.sizeIndex,
      bitrateIndex: this.bitrateIndex,
      encoderCategory: this.encoderCategory,
      audioMode: this.audioMode,
      audioTrack: this.audioTrack,
      resizeMode: this.resizeMode
    };
  }

  async enqueue(ui: UIContext): Promise<void> {
    const revision: number = this.pageRevision;
    if (!await this.restoreQueue(ui)) {
      return;
    }
    await this.waitForQueueEdits();
    if (revision !== this.pageRevision) {
      return;
    }
    if (this.busy || this.queueRunning || this.sourceUri.length === 0 || this.inspecting ||
      this.analysis.state !== 2) { return; }
    if (!this.validRange(this.analysis.durationUs)) {
      this.notice = LocalizedText.get($r('app.string.transcode_range_invalid')); return;
    }
    const request: TranscodeRequest = this.request(0, 0);
    const added: boolean = this.queue.add(this.sourceUri, this.sourceTitle, this.queueSettings(), this.grayscale,
      request.startTimeMs ?? 0, request.endTimeMs ?? 0, this.quality.snapshot(), this.rotation, this.watermarkText);
    await this.reportQueueAddition(ui, revision, added ? 1 : 0, 1);
  }

  async enqueueMany(ui: UIContext, gallery: boolean): Promise<void> {
    const revision: number = this.pageRevision;
    if (!await this.restoreQueue(ui) || revision !== this.pageRevision) { return; }
    if (this.busy || this.queueRunning || this.picking || this.exporting || this.inspecting || this.disposed ||
      !this.validRange()) { return; }
    const capacity: number = this.queue.remainingCapacity();
    if (capacity === 0) {
      this.queueAdditionNotice = '';
      return;
    }
    this.picking = true;
    try {
      const uris: string[] = await TranscodeSourcePicker.selectMany(ui, gallery, capacity);
      await this.waitForQueueEdits();
      if (revision !== this.pageRevision || uris.length === 0) {
        return;
      }
      const request: TranscodeRequest = this.request(0, 0);
      const settings: TranscodeQueueSettings = this.queueSettings();
      const quality: TranscodeQualitySnapshot = this.quality.snapshot();
      let added: number = 0;
      for (const uri of uris) {
        if (!this.queue.add(uri, getPlaybackTitle(uri), settings, this.grayscale,
          request.startTimeMs ?? 0, request.endTimeMs ?? 0, quality, this.rotation, this.watermarkText)) { break; }
        added++;
      }
      await this.reportQueueAddition(ui, revision, added, uris.length);
    } catch (error) { this.notice = JSON.stringify(error); } finally { this.picking = false; }
  }

  private async reportQueueAddition(ui: UIContext, revision: number, added: number, selected: number): Promise<void> {
    if (added === 0) {
      this.queueAdditionNotice = '';
      return;
    }
    const saved: boolean = await this.persistQueue(ui);
    if (revision !== this.pageRevision) { return; }
    if (!saved) {
      this.queueAdditionNotice = LocalizedText.get($r('app.string.transcode_queue_add_save_failed'));
      return;
    }
    if (added < selected) {
      this.queueAdditionNotice = LocalizedText.format($r('app.string.transcode_queue_added_partial'),
        added.toString(), (selected - added).toString());
    } else {
      this.queueAdditionNotice = LocalizedText.format($r('app.string.transcode_queue_added'), added.toString());
    }
  }

  pauseQueue(): void {
    this.queue.paused = true;
  }

  async changeQueue(ui: UIContext, change: (queue: TranscodeQueueModel) => void): Promise<void> {
    const revision: number = this.pageRevision;
    if (!await this.restoreQueue(ui) || revision !== this.pageRevision || this.exporting) {
      return;
    }
    this.queueEditTask = this.queueEditTask.then(async (): Promise<void> => {
      if (revision === this.pageRevision && !this.exporting) {
        await this.saveQueueEdit(ui, change, revision);
      }
    });
    await this.queueEditTask;
  }

  private async saveQueueEdit(ui: UIContext, change: (queue: TranscodeQueueModel) => void,
    revision: number): Promise<void> {
    try {
      const context = ui.getHostContext();
      if (context === undefined) {
        return;
      }
      const draft = new TranscodeQueueModel();
      draft.items = this.queue.items.slice();
      draft.activeId = this.queue.activeId;
      draft.stopOnFailure = this.queue.stopOnFailure;
      change(draft);
      await TranscodeQueueStore.save(context, draft);
      // 写盘期间转码进度仍可更新，保留任务当前的进度和状态。
      const active: TranscodeQueueItem | undefined = this.queue.items.find((item: TranscodeQueueItem): boolean =>
        item.id === draft.activeId);
      this.queue.items = draft.items.map((item: TranscodeQueueItem): TranscodeQueueItem =>
        active !== undefined && item.id === active.id ? active : item);
      this.queue.stopOnFailure = draft.stopOnFailure;
      if (revision === this.pageRevision) {
        this.queueAdditionNotice = '';
      }
    } catch (error) {
      const code: number | undefined = (error as BusinessError)?.code;
      Logger.warn('TranscodeQueue', `Save queue edit failed, code=${code ?? 'unknown'}`);
      if (revision === this.pageRevision) {
        this.queueAdditionNotice = LocalizedText.get($r('app.string.transcode_queue_edit_save_failed'));
      }
    }
  }

  private async waitForQueueEdits(): Promise<void> {
    // 等尾部任务，等待期间若有新编辑则一并等待。
    let pending: Promise<void>;
    do {
      pending = this.queueEditTask;
      await pending;
    } while (pending !== this.queueEditTask);
  }

  async persistQueue(ui: UIContext): Promise<boolean> {
    const context = ui.getHostContext();
    if (context === undefined || !this.queueReady) { return false; }
    try {
      await TranscodeQueueStore.save(context, this.queue);
      return true;
    } catch (error) { this.notice = JSON.stringify(error); return false; }
  }

  async restoreQueue(ui: UIContext): Promise<boolean> {
    const context: common.Context | undefined = ui.getHostContext();
    if (context === undefined || this.disposed) { return false; }
    if (this.queueRestoreTask !== undefined) { return await this.queueRestoreTask; }
    if (this.queueReady) { return true; }
    const revision: number = this.pageRevision;
    this.queueLoading = true;
    const task: Promise<boolean> = this.applyStoredQueue(context, revision);
    this.queueRestoreTask = task;
    try {
      return await task;
    } finally {
      if (this.queueRestoreTask === task) {
        this.queueRestoreTask = undefined;
        this.queueLoading = false;
      }
    }
  }

  private async applyStoredQueue(context: common.Context, revision: number): Promise<boolean> {
    try {
      const snapshot: TranscodeQueueSnapshot = await TranscodeQueueStore.restore(context);
      const reconciled: boolean = await this.reconcileStoredPublications(`${context.filesDir}/transcodes`, snapshot.items);
      if (revision !== this.pageRevision) { return false; }
      this.queue.items = snapshot.items;
      this.queue.stopOnFailure = snapshot.stopOnFailure;
      this.queue.items.forEach((item: TranscodeQueueItem): void => {
        if (item.state === 'running') { this.queue.update(item.id, 'interrupted', 0, item.resultPath); }
      });
      this.queue.paused = true;
      if (reconciled) {
        await TranscodeQueueStore.save(context, this.queue).catch((_error: Error): void => {
          if (revision === this.pageRevision) {
            this.notice = LocalizedText.get($r('app.string.transcode_queue_save_failed'));
          }
        });
      }
      if (revision !== this.pageRevision) { return false; }
      this.queueReady = true;
      return true;
    } catch (error) {
      if (revision === this.pageRevision) {
        const failure: BusinessError = error as BusinessError;
        Logger.warn('TranscodeQueue', `Restore queue failed, code=${failure?.code ?? 'unknown'}`);
        this.notice = LocalizedText.get($r('app.string.transcode_queue_restore_failed'));
      }
      return false;
    }
  }

  private publicationId(directory: string, path: string): string {
    const prefix: string = `${directory}/`;
    if (!path.startsWith(prefix) || !path.endsWith('.mp4')) { return ''; }
    const id: string = path.substring(prefix.length, path.length - '.mp4'.length);
    return TranscodeFilesModel.validId(id) ? id : '';
  }

  private duplicateCompletedPaths(items: TranscodeQueueItem[]): Set<string> {
    const seen: Set<string> = new Set<string>();
    const duplicates: Set<string> = new Set<string>();
    for (const item of items) {
      if (item.state !== 'completed' || item.resultPath.length === 0) {
        continue;
      }
      if (seen.has(item.resultPath)) {
        duplicates.add(item.resultPath);
      }
      seen.add(item.resultPath);
    }
    return duplicates;
  }

  // 发布先于队列终态写入，重启时用已登记的目标位置核对成品和报告。
  private async reconcileStoredPublications(directory: string, items: TranscodeQueueItem[]): Promise<boolean> {
    let changed: boolean = false;
    const duplicates: Set<string> = this.duplicateCompletedPaths(items);
    for (const item of items) {
      if (!['failed', 'publication_pending', 'running', 'interrupted', 'completed'].includes(item.state)) { continue; }
      const id: string = this.publicationId(directory, item.resultPath);
      if (id.length === 0) { continue; }
      try {
        const files: TranscodeHistoryFiles = await TranscodeFilesModel.readEntryFiles(directory, id);
        const owner: string | undefined = files.entry?.queueItemId;
        const owned: boolean = owner === item.id;
        const ambiguous: boolean = owner === undefined && item.state === 'completed' &&
          duplicates.has(item.resultPath) && files.entry?.reportUnavailable !== true;
        if ((owner !== undefined && !owned) || ambiguous) {
          item.state = item.state === 'publication_pending' ? 'failed' : 'interrupted';
          item.progress = 0;
          item.resultPath = '';
          changed = true;
        } else if (item.state === 'completed') {
          if (!files.hasOutput && await TranscodeFilesModel.publicationFilesMissing(directory, id)) {
            item.state = 'failed';
            item.progress = 0;
            item.resultPath = '';
            changed = true;
          } else if (!files.hasOutput && owned && files.entry?.publicationPending === true) {
            item.state = 'publication_pending';
            changed = true;
          }
        } else if (owned && files.hasOutput && files.entry?.hasFile === true) {
          item.state = 'completed';
          item.progress = 100;
          changed = true;
        } else if (owned && item.state !== 'publication_pending' && files.entry?.publicationPending === true) {
          item.state = 'publication_pending';
          changed = true;
        } else if (item.state === 'publication_pending' &&
          ((!owned && files.entry !== undefined && files.entry.reportUnavailable !== true) ||
            (files.entry?.publicationPending !== true &&
              await TranscodeFilesModel.publicationFilesMissing(directory, id)))) {
          item.state = 'failed';
          item.resultPath = '';
          changed = true;
        }
      } catch (error) {
        const failure: BusinessError = error as BusinessError;
        Logger.warn('TranscodeQueue', `Reconcile publication failed, code=${failure?.code ?? 'unknown'}`);
      }
    }
    return changed;
  }

  async runQueue(ui: UIContext): Promise<void> {
    const pageRevision: number = this.pageRevision;
    if (!await this.restoreQueue(ui)) {
      return;
    }
    await this.waitForQueueEdits();
    if (pageRevision !== this.pageRevision || this.queueRunning || this.busy || this.picking || this.exporting ||
      this.inspecting || this.disposed) {
      return;
    }
    this.queueRunning = true;
    try {
      const host: TranscodeQueueHost = {
        available: (): boolean => !MediaTaskCoordinator.busy() &&
          player.getState() === player.PlayerState.IDLE && !recorder.getDiagnostics().active,
        disposed: (): boolean => this.disposed,
        execute: async (item: TranscodeQueueItem): Promise<TranscodeQueueResult | undefined> => {
          try {
            return await this.executeQueueItem(ui, item);
          } finally {
            await this.waitForQueueEdits();
          }
        },
        persist: async (): Promise<boolean> => {
          await this.waitForQueueEdits();
          const saved: boolean = await this.persistQueue(ui);
          await this.waitForQueueEdits();
          return saved;
        },
        onExecutionError: (error: Error): void => {
          const failure: BusinessError = error as BusinessError;
          Logger.error('TranscodeQueue', `Queue item execution rejected, code=${failure?.code ?? 'unknown'}`);
          if (pageRevision === this.pageRevision) {
            this.notice = MediaFileActivity.isCleanupUnconfirmed() ?
              LocalizedText.get($r('app.string.transcode_close_unconfirmed')) :
              LocalizedText.get($r('app.string.transcode_failed'));
          }
        }
      };
      await this.queueRunner.run(this.queue, host);
    } finally { this.queue.activeId = ''; this.queueRunning = false; }
  }

  private async executeQueueItem(ui: UIContext, item: TranscodeQueueItem): Promise<TranscodeQueueResult | undefined> {
    this.sourceUri = item.uri; this.sourceTitle = item.title;
    this.analysis = idleTranscodeStatus();
    const settings: TranscodeQueueSettings = TranscodeQueueModel.settings(item);
    this.codecIndex = settings.codecIndex;
    this.modeIndex = settings.modeIndex;
    this.sizeIndex = settings.sizeIndex;
    this.bitrateIndex = settings.bitrateIndex;
    this.encoderCategory = settings.encoderCategory;
    this.audioMode = settings.audioMode;
    this.audioTrack = settings.audioTrack;
    this.grayscale = item.grayscale;
    this.resizeMode = settings.resizeMode;
    this.quality.restore(item.quality);
    this.clearPreview();
    this.rangeEnabled = (item.startTimeMs ?? 0) > 0 || (item.endTimeMs ?? 0) > 0;
    this.rangeStart = ((item.startTimeMs ?? 0) / 1000).toString();
    this.rangeEnd = (item.endTimeMs ?? 0) > 0 ? ((item.endTimeMs ?? 0) / 1000).toString() : '';
    const revision: number = this.pageRevision;
    const result: TranscodeExecutionResult | undefined = await this.execute(ui, {
      itemId: item.id,
      reserve: async (path: string): Promise<boolean> => {
        await this.waitForQueueEdits();
        this.queue.update(item.id, 'running', 0, path);
        const saved: boolean = await this.persistQueue(ui);
        if (!saved) { this.queue.paused = true; }
        return saved;
      }
    });
    if (result === undefined) { return undefined; }
    if (revision === this.pageRevision) { this.analysis = result.status; }
    if (result.entry?.publicationPending === true) {
      return {
        state: 4,
        progress: result.status.progress,
        path: `${result.directory}/${result.entry.id}.mp4`,
        publicationPending: true
      };
    }
    return { state: result.status.state, progress: result.status.progress, path: result.path };
  }

  // 找回记录需要异步校验，只有最后一次历史选择可以更新结果区。
  async openHistory(ui: UIContext, entry: TranscodeHistoryEntry): Promise<void> {
    const context: common.Context | undefined = ui.getHostContext();
    if (context === undefined || this.busy || this.queueRunning || this.exporting || this.picking ||
      this.disposed) {
      return;
    }
    if (!TranscodeFilesModel.validId(entry.id)) {
      return;
    }
    if (entry.reportUnavailable === true && entry.recovered !== true) {
      ++this.historyOpenSequence;
      this.notice = LocalizedText.get($r('app.string.transcode_history_report_unavailable'));
      return;
    }
    const directory: string = `${context.filesDir}/transcodes`;
    const revision: number = this.pageRevision;
    const sequence: number = ++this.historyOpenSequence;
    const recovered: boolean = entry.recovered === true;
    const hasFile: boolean | undefined = recovered && entry.publicationPending !== true ?
      await this.checkRecoveredOutput(directory, entry.id) : entry.hasFile;
    if (sequence !== this.historyOpenSequence || revision !== this.pageRevision || this.disposed) {
      return;
    }
    if (hasFile === undefined) {
      this.notice = MediaFileActivity.isCleanupUnconfirmed() ? this.recoveryNotice(false) :
        LocalizedText.get($r('app.string.transcode_resource_busy'));
      return;
    }
    this.activeEntry = entry;
    this.resultSourceUri = '';
    this.status = entry.status;
    this.resultPath = hasFile ? `${directory}/${entry.id}.mp4` : '';
    this.notice = entry.publicationPending === true ?
      LocalizedText.get($r('app.string.transcode_publication_pending')) :
      recovered ? this.recoveryNotice(hasFile) : entry.title;
  }

  async retryPublication(ui: UIContext, entry: TranscodeHistoryEntry | undefined): Promise<void> {
    const context: common.Context | undefined = ui.getHostContext();
    if (context === undefined || entry?.publicationPending !== true) { return; }
    await this.publishPendingOutput(ui, `${context.filesDir}/transcodes`, entry.id);
  }

  async retryQueuedPublication(ui: UIContext, queueId: string): Promise<void> {
    const revision: number = this.pageRevision;
    if (!await this.restoreQueue(ui) || revision !== this.pageRevision) { return; }
    const context: common.Context | undefined = ui.getHostContext();
    const item: TranscodeQueueItem | undefined = this.queue.items.find(
      (entry: TranscodeQueueItem): boolean => entry.id === queueId && entry.state === 'publication_pending');
    if (context === undefined || item === undefined) { return; }
    const directory: string = `${context.filesDir}/transcodes`;
    const id: string = this.publicationId(directory, item.resultPath);
    if (id.length === 0) {
      this.notice = LocalizedText.get($r('app.string.transcode_publication_retry_failed'));
      return;
    }
    await this.publishPendingOutput(ui, directory, id, queueId);
  }

  private async publishPendingOutput(ui: UIContext, directory: string, id: string, queueId?: string): Promise<void> {
    if (this.busy || this.queueRunning ||
      this.exporting || this.picking || this.inspecting || this.disposed || !MediaFileActivity.beginTranscode()) {
      return;
    }
    this.exporting = true;
    ++this.historyOpenSequence;
    const revision: number = this.pageRevision;
    try {
      await this.restoreQueue(ui);
      await this.waitForQueueEdits();
      if (revision !== this.pageRevision) { return; }
      const path: string = `${directory}/${id}.mp4`;
      if (TranscodeFilesModel.publicationRequiresRestart(path)) {
        this.notice = LocalizedText.get($r('app.string.transcode_publication_restart'));
        return;
      }
      if (await TranscodeFilesModel.publicationFilesMissing(directory, id)) {
        await this.markPublicationMissing(ui, directory, id, revision);
        return;
      }
      if (revision !== this.pageRevision) { return; }
      const files: TranscodeHistoryFiles = await TranscodeFilesModel.readEntryFiles(directory, id);
      if (revision !== this.pageRevision) { return; }
      const output: string = await TranscodeFilesModel.retryPublication(directory, id, queueId);
      const owner: TranscodeQueueItem | undefined = this.queue.items.find((item: TranscodeQueueItem): boolean =>
        item.id === files.entry?.queueItemId && item.resultPath === output &&
        ['publication_pending', 'failed', 'interrupted'].includes(item.state));
      if (owner !== undefined) {
        this.queue.update(owner.id, 'completed', 100, output);
      }
      const queueSaved: boolean = owner === undefined || await this.persistQueue(ui);
      if (revision === this.pageRevision) {
        this.resultPath = output;
        this.resultSourceUri = '';
        this.notice = LocalizedText.get(queueSaved ? $r('app.string.transcode_complete') :
          $r('app.string.transcode_published_queue_save_failed'));
      }
      await this.refreshPublishedOutput(directory, id, revision);
    } catch (error) {
      const failure: BusinessError = error as BusinessError;
      Logger.warn('Transcode', `Retry output publication failed, code=${failure?.code ?? 'unknown'}`);
      if (revision === this.pageRevision) {
        this.notice = MediaFileActivity.isCleanupUnconfirmed() ?
          LocalizedText.get($r('app.string.transcode_close_unconfirmed')) :
          LocalizedText.get($r('app.string.transcode_publication_retry_failed'));
      }
    } finally {
      this.exporting = false;
      MediaFileActivity.endTranscode();
    }
  }

  private async markPublicationMissing(ui: UIContext, directory: string, id: string, revision: number): Promise<void> {
    if (revision !== this.pageRevision) { return; }
    const path: string = `${directory}/${id}.mp4`;
    const matching: TranscodeQueueItem[] = this.queue.items.filter((item: TranscodeQueueItem): boolean =>
      item.state === 'publication_pending' && item.resultPath === path);
    for (const item of matching) {
      this.queue.update(item.id, 'failed', item.progress);
    }
    const saved: boolean = matching.length === 0 || await this.persistQueue(ui);
    if (revision !== this.pageRevision) { return; }
    this.notice = LocalizedText.get($r('app.string.transcode_publication_missing'));
    if (!saved) { this.notice += ` ${LocalizedText.get($r('app.string.transcode_queue_save_failed'))}`; }
    const historyEntry: TranscodeHistoryEntry | undefined = this.history.find(
      (entry: TranscodeHistoryEntry): boolean => entry.id === id);
    const report: TranscodeHistoryEntry | undefined = historyEntry ?? (this.activeEntry?.id === id ?
      this.activeEntry : undefined);
    if (report !== undefined) {
      report.publicationPending = false;
      report.hasFile = false;
      this.historyState.invalidate();
      this.historyState.reconcileEntry(id, report.recovered === true ? undefined : report);
      if (this.activeEntry?.id === id) {
        this.activeEntry = report.recovered === true ? undefined : report;
      }
    }
  }

  private async refreshPublishedOutput(directory: string, id: string, revision: number): Promise<void> {
    try {
      const published: TranscodeHistoryFiles = await TranscodeFilesModel.readEntryFiles(directory, id);
      if (revision === this.pageRevision) {
        this.historyState.reconcileEntry(id, published.entry);
        this.activeEntry = published.entry;
        this.status = published.entry?.status ?? idleTranscodeStatus();
      }
      await this.refreshHistory(directory);
    } catch (_error) {
      if (revision === this.pageRevision) {
        this.notice += ` ${LocalizedText.get($r('app.string.transcode_history_failed'))}`;
      }
    }
  }

  private async checkRecoveredOutput(directory: string, id: string): Promise<boolean | undefined> {
    if (!MediaFileActivity.beginLaunch()) {
      return undefined;
    }
    try {
      return await TranscodeFilesModel.verifyRecoveredOutput(directory, id);
    } catch (_error) {
      return false;
    } finally {
      MediaFileActivity.endLaunch();
    }
  }

  private recoveryNotice(verified: boolean): string {
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      return LocalizedText.get($r('app.string.transcode_close_unconfirmed'));
    }
    return LocalizedText.get(verified ? $r('app.string.transcode_recovered_reopen') :
      $r('app.string.transcode_recovered_invalid'));
  }

  async exportReport(ui: UIContext): Promise<void> {
    const context = ui.getHostContext();
    const entry: TranscodeHistoryEntry | undefined = this.activeEntry;
    if (context === undefined || entry === undefined || entry.recovered === true || this.busy || this.queueRunning ||
      entry.reportUnavailable === true || this.exporting) { return; }
    this.exporting = true;
    try {
      await TranscodeFilesModel.export(context, entry);
    } catch (error) {
      this.notice = (error as Error).message || JSON.stringify(error);
      if (MediaFileActivity.isCleanupUnconfirmed()) {
        const cleanup: string = LocalizedText.get($r('app.string.transcode_close_unconfirmed'));
        if (this.notice !== cleanup) { this.notice += ' · ' + cleanup; }
      }
    } finally {
      this.exporting = false;
    }
  }

  async deleteHistoryEntry(ui: UIContext, entry: TranscodeHistoryEntry): Promise<void> {
    const context: common.Context | undefined = ui.getHostContext();
    if (context === undefined || this.busy || this.queueRunning || this.exporting || this.picking ||
      this.historyLoading || this.disposed) { return; }
    if (!TranscodeFilesModel.validId(entry.id)) { return; }
    const revision: number = this.pageRevision;
    let confirmed: boolean = false;
    try {
      const confirm = await ui.getPromptAction().showDialog({
        title: LocalizedText.get($r('app.string.transcode_delete_file')),
        message: LocalizedText.get($r('app.string.transcode_delete_file_hint')),
        buttons: [{ text: LocalizedText.get($r('app.string.transcode_cancel')), color: '#667085' },
          { text: LocalizedText.get($r('app.string.transcode_delete_file')), color: '#C00000' }]
      });
      confirmed = confirm.index === 1;
    } catch (_error) { return; }
    if (!confirmed) {
      return;
    }
    // 先恢复队列，再移除已删除视频的引用。
    if (!await this.restoreQueue(ui)) { return; }
    await this.waitForQueueEdits();
    if (revision !== this.pageRevision || this.busy || this.queueRunning || this.exporting ||
      this.inspecting || this.picking ||
      player.getState() !== player.PlayerState.IDLE || recorder.getDiagnostics().active ||
      !MediaFileActivity.beginCleanup()) { return; }
    this.exporting = true;
    this.historyState.invalidate();
    try {
      await this.deleteStoredEntry(ui, `${context.filesDir}/transcodes`, entry.id);
    } finally {
      this.exporting = false;
      MediaFileActivity.endCleanup();
    }
  }

  private async deleteStoredEntry(ui: UIContext, directory: string, id: string): Promise<void> {
    let failure: Error | undefined = undefined;
    let files: TranscodeHistoryFiles = { entry: undefined, hasOutput: false };
    const absentPaths: Set<string> = new Set<string>();
    try {
      await TranscodeFilesModel.deleteEntry(directory, id, absentPaths);
    } catch (error) {
      failure = error as Error;
      try {
        files = await TranscodeFilesModel.readEntryFiles(directory, id);
      } catch (_error) {
        if (!absentPaths.has(`${directory}/${id}.mp4`)) {
          this.notice = failure.message || JSON.stringify(failure);
          return;
        }
        files.entry = this.retainReportAfterOutputDeletion(directory, id, absentPaths);
      }
    }
    this.historyState.reconcileEntry(id, files.entry);
    let queueSaved: boolean = true;
    if (this.reconcileDeletedEntry(directory, id, files)) {
      queueSaved = await this.persistQueue(ui);
    }
    try {
      await this.refreshHistory(directory);
    } catch (error) {
      failure = failure ?? (error as Error);
    }
    if (failure !== undefined) {
      this.notice = failure.message || JSON.stringify(failure);
    } else if (queueSaved) {
      this.notice = LocalizedText.get($r('app.string.transcode_file_deleted'));
    }
  }

  private retainReportAfterOutputDeletion(directory: string, id: string,
    absentPaths: Set<string>): TranscodeHistoryEntry | undefined {
    if (absentPaths.has(`${directory}/${id}.json`)) {
      return undefined;
    }
    const active: TranscodeHistoryEntry | undefined = this.activeEntry?.id === id ? this.activeEntry : undefined;
    const report: TranscodeHistoryEntry | undefined =
      this.history.find((item: TranscodeHistoryEntry): boolean => item.id === id) ?? active;
    if (report === undefined || report.recovered === true) {
      return undefined;
    }
    return {
      id: report.id,
      createdAt: report.createdAt,
      title: report.title,
      configuration: report.configuration,
      status: report.status,
      hasFile: false
    };
  }

  private reconcileDeletedEntry(directory: string, id: string, files: TranscodeHistoryFiles): boolean {
    const outputPath: string = `${directory}/${id}.mp4`;
    if (this.activeEntry?.id === id) {
      this.activeEntry = files.entry;
      this.status = files.entry?.status ?? idleTranscodeStatus();
    }
    if (files.hasOutput || files.entry?.publicationPending === true) {
      return false;
    }
    if (this.resultPath === outputPath) {
      this.resultPath = '';
      this.resultSourceUri = '';
    }
    const matchingItems: TranscodeQueueItem[] = this.queue.items.filter((item: TranscodeQueueItem): boolean =>
      item.resultPath === outputPath);
    for (const item of matchingItems) {
      this.queue.remove(item.id);
    }
    return matchingItems.length > 0;
  }

  async cleanOrphanFiles(ui: UIContext): Promise<void> {
    const context = ui.getHostContext();
    if (context === undefined || this.busy || this.queueRunning || this.exporting || this.picking || this.inspecting ||
      this.historyLoading || this.disposed) {
      return;
    }
    const revision: number = this.pageRevision;
    let confirmed: boolean = false;
    try {
      const confirm = await ui.getPromptAction().showDialog({
        title: LocalizedText.get($r('app.string.transcode_cleanup_orphans')),
        message: LocalizedText.get($r('app.string.transcode_cleanup_orphans_hint')),
        buttons: [{ text: LocalizedText.get($r('app.string.transcode_cancel')), color: '#667085' },
          { text: LocalizedText.get($r('app.string.transcode_cleanup_orphans')), color: '#C00000' }]
      });
      confirmed = confirm.index === 1;
    } catch (_error) { return; }
    if (!confirmed || revision !== this.pageRevision || this.busy || this.queueRunning || this.exporting ||
      this.inspecting || this.picking || this.historyLoading ||
      player.getState() !== player.PlayerState.IDLE || recorder.getDiagnostics().active ||
      !MediaFileActivity.beginCleanup()) { return; }
    this.exporting = true;
    this.historyState.invalidate();
    try {
      const directory: string = context.filesDir + '/transcodes';
      const result: MediaPartialCleanup = await TranscodeFilesModel.cleanupOrphans(directory);
      await this.refreshHistory(directory);
      if (revision === this.pageRevision) {
        this.notice = result.removed + result.failed === 0 ?
          LocalizedText.get($r('app.string.transcode_no_orphan_files')) :
          LocalizedText.format($r('app.string.task_partial_cleanup_summary'),
            result.removed.toString(), result.failed.toString());
      }
    } catch (error) {
      if (revision === this.pageRevision) {
        this.notice = JSON.stringify(error);
      }
    } finally {
      this.exporting = false;
      MediaFileActivity.endCleanup();
    }
  }

  async clearHistory(ui: UIContext): Promise<void> {
    await this.cleanOrphanFiles(ui);
  }
}
