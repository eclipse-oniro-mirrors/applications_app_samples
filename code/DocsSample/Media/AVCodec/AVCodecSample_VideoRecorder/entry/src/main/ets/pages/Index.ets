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

import { abilityAccessCtrl, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

import recorder from 'libentry.so';

import { RecorderOutputController, SaveResult } from '../controller/RecorderOutputController';

const DOMAIN: number = 0xD000;
const TAG: string = '[Sample_avcodecsample_videorecorder]';
const CAMERA_PERMISSION: Permissions = 'ohos.permission.CAMERA';
// SDK 26.0.0中，XComponent预览窗口的枚举值为0。
const PREVIEW_WINDOW_TYPE: XComponentType = 0;
const PREVIEW_RATIO: number = 9 / 16;
const PREVIEW_MAX_WIDTH: number = 248;

enum RecorderPhase {
  WAITING,
  OPENING,
  READY,
  STARTING,
  RECORDING,
  FINISHING,
  SAVING
}

@Entry
@Component
struct Index {
  @State private phase: RecorderPhase = RecorderPhase.WAITING;
  @State private modeLabel: Resource = $r('app.string.async_encoder_window');
  @State private modeSheetOpen: boolean = false;
  private readonly preview: XComponentController = new XComponentController();
  private surfaceId: string = '';
  private synchronous: boolean = false;
  private surfaceInput: boolean = true;
  private visible: boolean = false;
  private previewSurfaceId: string = '';
  private requestingPermission: boolean = false;
  private output: RecorderOutputController | undefined;

  onPageShow(): void {
    this.visible = true;
    void this.refreshPreview();
  }

  onPageHide(): void {
    // 系统授权和保存窗口期间，录制页仍持有本次操作。
    if (this.requestingPermission || this.phase === RecorderPhase.SAVING) {
      return;
    }
    this.visible = false;
    this.modeSheetOpen = false;
    void this.refreshPreview();
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.surfaceId = '';
    void this.refreshPreview();
  }

  build() {
    Column() {
      Column({ space: 12 }) {
        this.previewWindow()
        this.modeButton()
        this.recordButton()
      }
      .width('100%')
      .constraintSize({ maxWidth: 560 })
      .padding(24)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.recorder_page'))
  }

  @Builder
  private previewWindow(): void {
    XComponent({ id: 'cameraPreview', type: PREVIEW_WINDOW_TYPE, controller: this.preview })
      .width('100%')
      .constraintSize({ maxWidth: PREVIEW_MAX_WIDTH })
      .aspectRatio(PREVIEW_RATIO)
      .backgroundColor(Color.Black)
      .borderRadius(24)
      .clip(true)
      .margin({ bottom: 8 })
      .onLoad((): void => {
        this.surfaceId = this.preview.getXComponentSurfaceId();
        void this.refreshPreview();
      })
      .onDestroy((): void => {
        this.surfaceId = '';
        void this.refreshPreview();
      })
  }

  @Builder
  private modeButton(): void {
    Button() {
      Column({ space: 4 }) {
        Text($r('app.string.choose_recording_mode'))
          .fontSize(14)
          .fontColor($r('app.color.recorder_secondary_text'))
        Text(this.modeLabel)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.recorder_text'))
      }
    }
    .id('recordingMode')
    .buttonStyle(ButtonStyleMode.NORMAL)
    .enabled(this.phase === RecorderPhase.READY || this.phase === RecorderPhase.WAITING)
    .onClick((): void => { this.modeSheetOpen = true; })
    .bindSheet($$this.modeSheetOpen, this.modeSheet, {
      height: SheetSize.FIT_CONTENT,
      preferType: SheetType.CENTER,
      width: '92%',
      backgroundColor: $r('app.color.recorder_page'),
      dragBar: false,
      showClose: false
    })
    .buttonAppearance()
  }

  @Builder
  private modeSheet(): void {
    Column({ space: 12 }) {
      Text($r('app.string.recording_mode'))
        .fontSize(22)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.recorder_text'))
      this.modeOption($r('app.string.async_encoder_window'), false, true)
      this.modeOption($r('app.string.async_buffer'), false, false)
      this.modeOption($r('app.string.sync_encoder_window'), true, true)
      this.modeOption($r('app.string.sync_buffer'), true, false)
    }
    .padding(24)
    .width('100%')
  }

  @Builder
  private modeOption(label: Resource, synchronous: boolean, surfaceInput: boolean): void {
    Button(label)
      .buttonStyle(ButtonStyleMode.NORMAL)
      .fontSize(18)
      .fontColor($r('app.color.recorder_text'))
      .onClick((): void => {
        this.synchronous = synchronous;
        this.surfaceInput = surfaceInput;
        this.modeLabel = label;
        this.modeSheetOpen = false;
      })
      .buttonAppearance()
  }

  @Builder
  private recordButton(): void {
    Button(this.phase === RecorderPhase.RECORDING || this.phase === RecorderPhase.FINISHING ?
      $r('app.string.stop_recording') : $r('app.string.start_recording'))
      .id('recordVideo')
      .buttonStyle(ButtonStyleMode.NORMAL)
      .fontSize(18)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.recorder_text'))
      .enabled(this.phase === RecorderPhase.READY || this.phase === RecorderPhase.WAITING ||
        this.phase === RecorderPhase.RECORDING)
      .onClick((): void => { void this.handleRecordButton(); })
      .buttonAppearance()
  }

  @Styles
  private buttonAppearance(): void {
    .width('100%')
    .constraintSize({ minHeight: 72 })
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.recorder_card'))
    .border({ width: 1, color: $r('app.color.recorder_outline'), radius: 20 })
  }

  private async handleRecordButton(): Promise<void> {
    if (this.phase === RecorderPhase.RECORDING) {
      await this.stopRecording(true);
      return;
    }
    if (this.phase === RecorderPhase.WAITING) {
      await this.refreshPreview();
    }
    if (this.phase === RecorderPhase.READY) {
      await this.startRecording();
    }
  }

  private async refreshPreview(): Promise<void> {
    const desired: string = this.visible ? this.surfaceId : '';
    if (this.phase === RecorderPhase.RECORDING && this.previewSurfaceId !== desired) {
      await this.stopRecording(false);
      return;
    }
    if (this.phase !== RecorderPhase.WAITING && this.phase !== RecorderPhase.READY) {
      return;
    }
    if (this.previewSurfaceId.length > 0 && this.previewSurfaceId !== desired) {
      this.phase = RecorderPhase.FINISHING;
      try {
        await recorder.closePreview();
      } catch (_error) {
        hilog.error(DOMAIN, TAG, 'Close camera preview failed');
      }
      this.previewSurfaceId = '';
      this.phase = RecorderPhase.WAITING;
    }
    if (this.visible && this.surfaceId.length > 0 && this.phase === RecorderPhase.WAITING) {
      await this.openPreview(this.surfaceId);
    }
  }

  private async openPreview(surfaceId: string): Promise<void> {
    this.phase = RecorderPhase.OPENING;
    try {
      if (!canIUse('SystemCapability.Multimedia.Camera.Core')) {
        this.showMessage($r('app.string.preview_failed'));
      } else if (await this.requestCameraPermission()) {
        if (this.visible && this.surfaceId === surfaceId) {
          if (await recorder.openPreview(surfaceId)) {
            this.previewSurfaceId = surfaceId;
          } else {
            this.showMessage($r('app.string.preview_failed'));
          }
        }
      } else {
        this.showMessage($r('app.string.camera_permission_needed'));
      }
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Open camera preview failed');
      this.showMessage($r('app.string.preview_failed'));
    }
    this.phase = this.previewSurfaceId.length > 0 ? RecorderPhase.READY : RecorderPhase.WAITING;
    if (!this.visible || this.surfaceId !== surfaceId) {
      await this.refreshPreview();
    }
  }

  private async requestCameraPermission(): Promise<boolean> {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.requestingPermission = true;
    try {
      const access: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const result: PermissionRequestResult = await access.requestPermissionsFromUser(
        context, [CAMERA_PERMISSION]);
      return result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } finally {
      this.requestingPermission = false;
    }
  }

  private async startRecording(): Promise<void> {
    this.phase = RecorderPhase.STARTING;
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const output: RecorderOutputController = new RecorderOutputController(context);
    const fd: number = output.open();
    let started: boolean = false;
    try {
      started = fd >= 0 && await recorder.start(fd, this.synchronous, this.surfaceInput);
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Start recording failed');
    }
    if (started) {
      this.output = output;
      this.phase = RecorderPhase.RECORDING;
    } else {
      output.close();
      output.discard();
      this.phase = RecorderPhase.READY;
      this.showMessage($r('app.string.record_failed'));
    }
    if (!this.visible || this.previewSurfaceId !== this.surfaceId) {
      await this.refreshPreview();
    }
  }

  private async stopRecording(save: boolean): Promise<void> {
    this.phase = RecorderPhase.FINISHING;
    let finished: boolean = false;
    try {
      finished = await recorder.stop();
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Finalize recording failed');
    }
    const output: RecorderOutputController | undefined = this.output;
    if (output !== undefined) {
      const closed: boolean = output.close();
      if (finished && closed && save && this.visible && this.previewSurfaceId === this.surfaceId) {
        await this.saveRecording(output);
      } else if (save) {
        this.showMessage($r('app.string.record_failed'));
      }
      output.discard();
      this.output = undefined;
    }
    this.phase = RecorderPhase.READY;
    await this.refreshPreview();
  }

  private async saveRecording(output: RecorderOutputController): Promise<void> {
    this.phase = RecorderPhase.SAVING;
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const result: SaveResult = await output.save(context);
    if (result === SaveResult.SAVED) {
      this.showMessage($r('app.string.record_saved'));
    } else if (result === SaveResult.CANCELLED) {
      this.showMessage($r('app.string.record_save_cancelled'));
    } else {
      this.showMessage($r('app.string.record_save_failed'));
    }
  }

  private showMessage(message: Resource): void {
    if (this.visible && this.surfaceId.length > 0) {
      try {
        this.getUIContext().getPromptAction().showToast({ message });
      } catch (_error) {
        hilog.warn(DOMAIN, TAG, 'Show recording status failed');
      }
    }
  }
}
