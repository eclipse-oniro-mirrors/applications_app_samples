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

import recorder from 'librecorder.so';

import { RecorderOutputController, SaveResult } from '../controller/RecorderOutputController';

const DOMAIN: number = 0xD000;
const TAG: string = '[Sample_avcodecsample_recorder_wiki]';
const CAMERA_PERMISSION: Permissions = 'ohos.permission.CAMERA';
// SDK 26.0.0中，XComponent预览窗口的枚举值为0。
const PREVIEW_WINDOW_TYPE: XComponentType = 0;
const PREVIEW_RATIO: number = 9 / 16;
const PREVIEW_MAX_WIDTH: number = 280;

enum RecorderPhase {
  WAITING,
  OPENING,
  READY,
  STARTING,
  RECORDING,
  FINISHING,
  SAVING,
  RETRY_SAVE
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
  private previewOpen: boolean = false;
  private requestingPermission: boolean = false;
  private output: RecorderOutputController | undefined;

  onPageShow(): void {
    this.visible = true;
    void this.openPreview();
  }

  onPageHide(): void {
    // 系统授权和保存窗口期间，录制页仍持有本次操作。
    if (this.requestingPermission || this.phase === RecorderPhase.SAVING) {
      return;
    }
    this.visible = false;
    void this.releasePreview();
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.surfaceId = '';
    void this.releasePreview();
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
        void this.openPreview();
      })
      .onDestroy((): void => {
        this.surfaceId = '';
        void this.releasePreview();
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
      $r('app.string.stop_recording') : this.phase === RecorderPhase.RETRY_SAVE ?
      $r('app.string.retry_save_recording') : $r('app.string.start_recording'))
      .id('recordVideo')
      .buttonStyle(ButtonStyleMode.NORMAL)
      .fontSize(18)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.recorder_text'))
      .enabled(this.phase === RecorderPhase.READY || this.phase === RecorderPhase.WAITING ||
        this.phase === RecorderPhase.RECORDING || this.phase === RecorderPhase.RETRY_SAVE)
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
    if (this.phase === RecorderPhase.WAITING) {
      await this.openPreview();
    }
    if (this.phase === RecorderPhase.READY) {
      await this.startRecording();
    } else if (this.phase === RecorderPhase.RECORDING) {
      await this.stopRecording(true);
    } else if (this.phase === RecorderPhase.RETRY_SAVE) {
      await this.saveRecording();
    }
  }

  private async openPreview(): Promise<void> {
    const surfaceId: string = this.surfaceId;
    if (!this.visible || surfaceId.length === 0 || this.phase !== RecorderPhase.WAITING) {
      return;
    }
    this.phase = RecorderPhase.OPENING;
    try {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.requestingPermission = true;
      const access: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const permissions: PermissionRequestResult = await access.requestPermissionsFromUser(
        context, [CAMERA_PERMISSION]);
      this.requestingPermission = false;
      if (permissions.authResults[0] !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        this.showMessage($r('app.string.camera_permission_needed'));
      } else if (this.visible && this.surfaceId === surfaceId) {
        this.previewOpen = await recorder.openPreview(surfaceId);
        if (!this.previewOpen) {
          this.showMessage($r('app.string.preview_failed'));
        }
      }
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Open camera preview failed');
      this.showMessage($r('app.string.preview_failed'));
    } finally {
      this.requestingPermission = false;
    }
    this.phase = this.previewOpen ? RecorderPhase.READY : RecorderPhase.WAITING;
    if (!this.visible || this.surfaceId !== surfaceId) {
      await this.releasePreview();
    }
  }

  private async startRecording(): Promise<void> {
    this.phase = RecorderPhase.STARTING;
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const output: RecorderOutputController = new RecorderOutputController(context);
    this.output = output;
    const fd: number = output.open();
    try {
      if (fd >= 0 && await recorder.start(fd, this.synchronous, this.surfaceInput)) {
        this.phase = RecorderPhase.RECORDING;
        if (!this.visible || this.surfaceId.length === 0) {
          await this.releasePreview();
        }
        return;
      }
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Start recording failed');
    }
    output.close();
    this.resetOutput($r('app.string.record_failed'));
    if (!this.visible || this.surfaceId.length === 0) {
      await this.releasePreview();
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
    const fileClosed: boolean = this.output?.close() ?? true;
    if (finished && fileClosed && save && this.visible && this.surfaceId.length > 0) {
      await this.saveRecording();
    } else {
      this.resetOutput(finished && fileClosed ?
        $r('app.string.record_interrupted') : $r('app.string.record_failed'));
    }
    if (!this.visible || this.surfaceId.length === 0) {
      await this.releasePreview();
    }
  }

  private async releasePreview(): Promise<void> {
    if (this.phase === RecorderPhase.RECORDING) {
      await this.stopRecording(false);
      return;
    }
    if (this.phase !== RecorderPhase.READY && this.phase !== RecorderPhase.WAITING &&
      this.phase !== RecorderPhase.RETRY_SAVE) {
      return;
    }
    if (this.previewOpen) {
      const previous: RecorderPhase = this.phase;
      this.phase = RecorderPhase.FINISHING;
      await recorder.closePreview();
      this.previewOpen = false;
      this.phase = previous === RecorderPhase.RETRY_SAVE ? previous : RecorderPhase.WAITING;
      if (this.visible && this.surfaceId.length > 0) {
        void this.openPreview();
      }
    }
    if (this.surfaceId.length === 0 && this.phase === RecorderPhase.RETRY_SAVE) {
      this.resetOutput($r('app.string.record_interrupted'));
    }
  }

  private async saveRecording(): Promise<void> {
    const output: RecorderOutputController | undefined = this.output;
    if (output === undefined) {
      return;
    }
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.phase = RecorderPhase.SAVING;
    const result: SaveResult = await output.save(context);
    if (result === SaveResult.SAVED) {
      this.resetOutput($r('app.string.record_saved'));
    } else if (result === SaveResult.CANCELLED) {
      this.resetOutput($r('app.string.record_save_cancelled'));
    } else if (this.surfaceId.length > 0) {
      this.phase = RecorderPhase.RETRY_SAVE;
      this.showMessage($r('app.string.record_save_failed'));
    } else {
      this.resetOutput($r('app.string.record_failed'));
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

  private resetOutput(message: Resource): void {
    this.output?.discard();
    this.output = undefined;
    this.phase = this.previewOpen ? RecorderPhase.READY : RecorderPhase.WAITING;
    this.showMessage(message);
  }
}
