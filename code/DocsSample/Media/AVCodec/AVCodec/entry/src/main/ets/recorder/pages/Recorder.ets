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
import { display } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import recorder from 'librecorder.so';
import { LocalizedText } from '../../common/LocalizedText';
import { dateTime } from '../../common/utils/DateTimeUtil';
import { CameraDataModel } from '../../model/CameraDataModel';
import { RecordingHistoryModel } from '../../model/RecordingHistoryModel';
import { RecordingPhase, RecordingResultInfo, RecordingSessionController } from '../../controller/RecordingSessionController';
import { CameraCleanupResult, CameraSessionController } from '../../controller/CameraSessionController';
import { RecorderDiagnosticsController } from '../../controller/RecorderDiagnosticsController';
import { RecorderSegmentController } from '../../controller/RecorderSegmentController';
import { RecorderLaunchController } from '../../controller/RecorderLaunchController';
import { RecorderLiveParameters } from '../../components/recorder/RecorderLiveParameters';
import { RecorderDiagnosticsPanel } from '../../components/recorder/RecorderDiagnosticsPanel';
import Logger from '../../common/utils/Logger';
import { ScreenOnController } from '../../controller/ScreenOnController';
import { RecorderSnapshotController } from '../../controller/RecorderSnapshotController';

const CAMERA_STOP_NOTICE_MS: number = 5000;
const CAMERA_FRAME_END_WAIT_MS: number = 5000;

@Entry
@Component
struct Recorder {
  @State private phase: RecordingPhase = RecordingPhase.PREPARING;
  @State private elapsed: number = 0;
  @State private compact: string = '';
  @State private details: string = '';
  @State private pauseBusy: boolean = false;
  @State private capturing: boolean = false;
  private data: CameraDataModel = new CameraDataModel();
  private session: RecordingSessionController = new RecordingSessionController();
  private camera: CameraSessionController = new CameraSessionController();
  private diagnostics: RecorderDiagnosticsController = new RecorderDiagnosticsController();
  private segments: RecorderSegmentController = new RecorderSegmentController();
  private launch: RecorderLaunchController = new RecorderLaunchController();
  private switchingTask: Promise<void> | undefined = undefined;
  private ending: boolean = false;
  private showResultOnFinish: boolean = true;
  private segmentFailed: boolean = false;
  private currentFinalized: boolean = false;
  private previewController: XComponentController = new XComponentController();
  private finishTask: Promise<void> | undefined = undefined;
  private result: RecordingResultInfo | undefined = undefined;
  private canNavigate: boolean = true;
  private navigating: boolean = false;
  private finalizeWarning: string = '';
  private zoom: number = 1;

  aboutToAppear(): void {
    this.data = this.getUIContext().getRouter().getParams() as CameraDataModel;
  }

  onBackPress(): boolean { void this.finish(false); return true; }
  onPageHide(): void {
    if (!this.navigating) { this.canNavigate = false; void this.finish(false); }
  }
  onPageShow(): void {
    this.canNavigate = true;
    if (this.finishTask !== undefined) { void this.finishTask.then((): void => this.navigate(false)); }
  }
  aboutToDisappear(): void { this.canNavigate = false; this.diagnostics.stop(); void this.finish(false); }

  private async prepare(): Promise<void> {
    if (this.ending || !this.canNavigate) { return; }
    try {
      this.session.bindCameraInput();
      await this.camera.prepare(this.getUIContext(), this.data, this.previewController.getXComponentSurfaceId());
      if (this.ending || !this.canNavigate) { return; }
      this.session.ready();
      if (this.session.phase === RecordingPhase.READY) { this.phase = RecordingPhase.READY; }
    } catch (error) {
      if (this.ending || !this.canNavigate) { return; }
      this.session.mark('camera.failed', 'prepare_failed');
      this.compact = LocalizedText.get($r('app.string.recorder_start_failed'));
      if (this.data.bufferInput) {
        this.getUIContext().getPromptAction().showToast({
          message: LocalizedText.get($r('app.string.recorder_buffer_combination_unavailable')), duration: 5000
        });
      }
      Logger.error('Recorder', String(error));
      await this.finish(true);
    }
  }

  private async start(): Promise<void> {
    if (this.ending || !this.canNavigate || this.phase !== RecordingPhase.READY) { return; }
    this.phase = RecordingPhase.PREPARING;
    try {
      await this.beginCapture();
    } catch (error) {
      this.session.mark('camera.failed', 'start_failed');
      Logger.error('Recorder', String(error));
      await this.finish(true);
    }
  }

  private async beginCapture(): Promise<void> {
    if (!this.session.start()) { throw new Error('Native recorder start failed'); }
    await this.camera.start();
    this.session.mark('camera.started');
    if (this.ending) { return; }
    this.phase = RecordingPhase.RECORDING;
    void ScreenOnController.setRecordingActive(true);
    this.segments.started(0);
    this.diagnostics.start(this.data.enableDualOutput, this.data.stopOnLowSpace,
      (compact: string, details: string): void => {
        this.compact = compact; this.details = details;
        this.elapsed = Math.floor(this.session.elapsedSeconds());
        if (this.phase === RecordingPhase.RECORDING && !this.pauseBusy &&
          this.segments.due(this.data, recorder.getDiagnostics(),
            this.session.elapsedSeconds() * 1000)) { this.rotateSegment(); }
      }, (): void => {
        if (this.data.stopOnLowSpace && recorder.getDiagnostics().active &&
          recorder.getDiagnostics().failure.stage.length === 0) { this.session.mark('storage.stop_requested'); }
        void this.finish(true);
      });
  }

  private rotateSegment(): void {
    if (this.switchingTask !== undefined || this.ending || this.phase !== RecordingPhase.RECORDING) { return; }
    this.phase = RecordingPhase.FINALIZING;
    this.diagnostics.stop();
    this.compact = LocalizedText.get($r('app.string.rec_segments_switching'));
    this.switchingTask = this.switchSegment();
    void this.switchingTask.finally((): void => {
      this.switchingTask = undefined;
      if (this.ending) { void this.finish(this.showResultOnFinish); }
    });
  }

  private async togglePause(): Promise<void> {
    if (this.pauseBusy || this.ending) { return; }
    this.pauseBusy = true;
    try {
      if (!await this.session.setPaused(this.phase !== RecordingPhase.PAUSED)) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.recorder_pause_failed') });
      }
      if (!this.ending) {
        this.phase = this.session.phase;
        void ScreenOnController.setRecordingActive(this.phase === RecordingPhase.RECORDING);
      }
    } finally { this.pauseBusy = false; }
  }

  private async finalizeSegment(): Promise<void> {
    if (this.currentFinalized) { return; }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const result = await this.session.finish(context, this.data,
      (): Promise<void> => this.stopCamera(), (): Promise<CameraCleanupResult> => this.camera.release(),
      (): void => {
        this.compact = LocalizedText.get($r('app.string.recorder_waiting_camera_release'));
      });
    if (this.session.previewCleanupFailed && this.canNavigate) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.recorder_gallery_cleanup_failed') });
    }
    this.currentFinalized = true;
    this.segments.add(result);
    if (result !== undefined && !result.complete) { this.segmentFailed = true; this.ending = true; }
    if (result?.cameraCleanupPending === true) { this.ending = true; }
  }

  private async switchSegment(): Promise<void> {
    try {
      await this.finalizeSegment();
      if (this.ending || !this.canNavigate) { return; }
      if (!this.segments.canContinue()) {
        this.ending = true;
        this.getUIContext().getPromptAction().showToast({
          message: LocalizedText.get($r('app.string.rec_segments_limit_reached'))
        });
        return;
      }
      this.data.segmentIndex++;
      const launched: boolean = await this.launch.launch(this.getUIContext(), this.data, false);
      if (launched || recorder.getDiagnostics().active) {
        this.currentFinalized = false;
        this.session = new RecordingSessionController();
        this.camera = new CameraSessionController();
      }
      if (!launched) { throw new Error('Unable to initialize the next recording segment'); }
      if (this.ending) { return; }
      this.session.bindCameraInput();
      await this.camera.prepare(this.getUIContext(), this.data, this.previewController.getXComponentSurfaceId());
      this.session.ready();
      if (!this.ending) { await this.beginCapture(); }
    } catch (error) {
      this.segmentFailed = true; this.ending = true;
      Logger.error('Recorder', 'Segment switch failed: ' + JSON.stringify(error));
    }
  }

  private async stopCamera(): Promise<void> {
    const previousStatus: string = this.compact;
    let frameTimer: number = -1;
    let acceptFrameEnd: boolean = true;
    let frameEnded: boolean = false;
    let complete: (() => void) | undefined = undefined;
    const frameEnd = new Promise<void>((resolve: () => void): void => { complete = resolve; });
    const stopTimer: number = setTimeout((): void => {
      this.session.mark('camera.stop_timeout', 'pending');
      this.compact = LocalizedText.get($r('app.string.recorder_waiting_camera_stop'));
    }, CAMERA_STOP_NOTICE_MS);
    try {
      const waiting: boolean = await this.camera.stop((): void => {
        if (!acceptFrameEnd || frameEnded) { return; }
        frameEnded = true;
        this.session.mark('camera.frame_end');
        complete?.();
      });
      clearTimeout(stopTimer);
      if (!waiting || frameEnded) { return; }
      this.compact = LocalizedText.get($r('app.string.recorder_waiting_camera_frame'));
      frameTimer = setTimeout((): void => {
        acceptFrameEnd = false;
        this.session.mark('camera.frame_end_timeout', 'timeout');
        complete?.();
      }, CAMERA_FRAME_END_WAIT_MS);
      await frameEnd;
    } finally {
      clearTimeout(stopTimer);
      if (frameTimer >= 0) { clearTimeout(frameTimer); }
      acceptFrameEnd = false;
      this.compact = previousStatus;
    }
  }

  private async finish(showResult: boolean): Promise<void> {
    void ScreenOnController.setRecordingActive(false);
    this.ending = true;
    // A Back/hide request wins over an automatic failure result during segment switching.
    this.showResultOnFinish = this.showResultOnFinish && showResult;
    this.diagnostics.stop();
    if (this.finishTask === undefined) {
      this.phase = RecordingPhase.FINALIZING;
      this.finishTask = this.finalize();
    }
    await this.finishTask;
  }

  private async finalize(): Promise<void> {
    try {
      if (this.switchingTask !== undefined) { await this.switchingTask; }
      await this.finalizeSegment();
      this.result = this.segments.result(this.data.recordingGroupId, this.segmentFailed);
      this.phase = this.result?.complete === true ? RecordingPhase.FINISHED : RecordingPhase.FAILED;
    } catch (error) {
      this.result = this.segments.result(this.data.recordingGroupId, true);
      this.phase = RecordingPhase.FAILED;
      this.finalizeWarning = this.getFinalizeWarning();
      this.compact = this.finalizeWarning;
      Logger.error('Recorder', String(error));
    }
    if (this.result?.complete === false) {
      try {
        const history = new RecordingHistoryModel();
        await history.load(this.getUIContext().getHostContext() as common.UIAbilityContext);
        const saved: boolean = await history.markIncomplete(this.data.recordingGroupId);
        if (this.result !== undefined) { this.result.historySaved = saved; }
      } catch (error) { Logger.warn('Recorder', 'History update failed: ' + JSON.stringify(error)); }
    }
    this.navigate(this.showResultOnFinish);
  }

  private getFinalizeWarning(): string {
    if (this.session.cameraStopUnconfirmed) {
      return LocalizedText.get($r('app.string.recorder_camera_stop_unconfirmed'));
    }
    return LocalizedText.get(this.session.nativeReleaseUnconfirmed ?
      $r('app.string.recorder_native_release_unconfirmed') : $r('app.string.recorder_finalize_failed'));
  }

  private navigate(showResult: boolean): void {
    if (!this.canNavigate || this.navigating || this.session.cameraStopUnconfirmed) { return; }
    this.navigating = true;
    const warning: string = this.finalizeWarning;
    if (warning.length > 0) {
      this.finalizeWarning = '';
      try {
        this.getUIContext().getPromptAction().showToast({ message: warning });
      } catch (error) {
        const code: number = (error as BusinessError).code;
        Logger.warn('Recorder', `Show finalization warning failed, code=${code ?? 'unknown'}`);
      }
    }
    if (showResult && this.result !== undefined) {
      void this.getUIContext().getRouter().replaceUrl({ url: 'recorder/pages/RecordingResult',
        params: this.result }).catch((): void => {
          this.navigating = false;
          this.getUIContext().getRouter().back();
        });
    } else { this.getUIContext().getRouter().back(); }
  }

  // 抓拍在Native工作线程等待下一帧，页面只处理保存结果。
  private async captureFrame(): Promise<void> {
    if (this.capturing) { return; }
    this.capturing = true;
    const context = this.getUIContext().getHostContext();
    try {
      if (context === undefined) { throw new Error('Recorder host context is unavailable'); }
      const saved: boolean = await RecorderSnapshotController.captureAndSave(context);
      if (saved) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.recorder_capture_saved') });
      }
    } catch (error) {
      const failure: BusinessError = error as BusinessError;
      Logger.warn('Recorder', 'Frame capture failed: ' + failure.code + ' ' + failure.message);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.recorder_capture_failed') });
    } finally {
      this.capturing = false;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      XComponent({ id: 'recorderXComponent', type: 0, controller: this.previewController })
        .onLoad((): void => { void this.prepare(); })
        .width('100%')
        .height((display.getDefaultDisplaySync().width * this.data.cameraWidth / this.data.cameraHeight) + 'px')
        .gesture(PinchGesture()
          .onActionUpdate((event: GestureEvent): void => this.camera.zoom(this.zoom * event.scale))
          .onActionEnd((): void => { this.zoom = this.camera.zoomRatio(); }))
      Column() {
        Column({ space: 8 }) {
          if (this.phase === RecordingPhase.RECORDING || this.phase === RecordingPhase.PAUSED) {
            Text(dateTime(this.elapsed)).fontSize(27).fontColor(Color.White)
            if (this.phase === RecordingPhase.PAUSED) {
              Text($r('app.string.recorder_paused')).fontColor(Color.White)
            }
          }
          if (this.compact.length > 0) {
            RecorderDiagnosticsPanel({ compactText: this.compact, detailText: this.details,
              detailHeight: Math.min(220, this.getUIContext().px2vp(display.getDefaultDisplaySync().height) * 0.24) })
          }
        }.width('100%').hitTestBehavior(HitTestMode.Transparent)
        Column({ space: 8 }) {
          if (this.phase === RecordingPhase.RECORDING) {
            RecorderLiveParameters({ recording: true, dualOutput: this.data.enableDualOutput })
          }
          if (this.phase === RecordingPhase.RECORDING || this.phase === RecordingPhase.PAUSED) {
            if (this.data.bufferInput && !this.data.enableDualOutput) {
              Button(this.phase === RecordingPhase.PAUSED ? $r('app.string.recorder_resume') :
                $r('app.string.recorder_pause')).enabled(!this.pauseBusy)
                .onClick((): void => { void this.togglePause(); })
            } else {
              Text($r('app.string.recorder_pause_hint')).fontSize(12).fontColor('#DDDDDD').maxLines(3)
            }
          }
          if (this.phase === RecordingPhase.RECORDING && this.data.bufferInput) {
            Button($r('app.string.recorder_capture_frame')).enabled(!this.capturing)
              .onClick((): void => { void this.captureFrame(); })
          }
          Button(this.phase === RecordingPhase.RECORDING || this.phase === RecordingPhase.PAUSED ?
            $r('app.string.end_recording') :
            this.phase === RecordingPhase.FINALIZING ? $r('app.string.rec_result_finalizing') : $r('app.string.start_recording'))
            .backgroundColor('#E67E22').fontColor(Color.White)
            .enabled(this.phase === RecordingPhase.READY || this.phase === RecordingPhase.RECORDING ||
              this.phase === RecordingPhase.PAUSED)
            .onClick((): void => {
              if (this.phase === RecordingPhase.READY) { void this.start(); } else { void this.finish(true); }
            })
        }.width('100%')
      }.width('100%').height('100%').padding({ left: 12, right: 12, top: 16, bottom: 24 })
        .justifyContent(FlexAlign.SpaceBetween).hitTestBehavior(HitTestMode.Transparent)
    }.width('100%').height('100%').backgroundColor(Color.Black)
  }
}
