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
import { hilog } from '@kit.PerformanceAnalysisKit';

import player from 'libentry.so';

import { pickVideo } from '../controller/PlaybackSourceController';

const LOG_DOMAIN: number = 0xD000;
const LOG_TAG: string = '[Sample_AVCodecSample_VideoPlayer_WiKi]';
// SDK 26.0.0中，XComponent播放窗口对应的枚举值为0。
const VIDEO_WINDOW_TYPE: XComponentType = 0;

@Entry
@Component
struct Index {
  @State private surfaceId: string = '';
  @State private busy: boolean = false;
  @State private modeLabel: Resource = $r('app.string.async_direct_output');
  @State private modeSheetOpen: boolean = false;
  @State private sourceSheetOpen: boolean = false;
  @State private renderDirectly: boolean = true;
  private readonly surfaceController: XComponentController = new XComponentController();
  private readonly bufferController: XComponentController = new XComponentController();
  private synchronous: boolean = false;

  build() {
    Column() {
      this.playerContent()
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.player_page'))
  }

  @Builder
  private playerContent(): void {
    Column({ space: 12 }) {
      if (this.renderDirectly) {
        this.videoWindow('videoSurface', this.surfaceController, true)
      } else {
        this.videoWindow('videoBuffer', this.bufferController, false)
      }
      this.modeButton()
      this.playButton()
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .padding(24)
  }

  @Builder
  private videoWindow(id: string, controller: XComponentController, renderDirectly: boolean): void {
    XComponent({ id: id, type: VIDEO_WINDOW_TYPE, controller: controller })
      .width('100%')
      .aspectRatio(16 / 9)
      .backgroundColor(Color.Black)
      .borderRadius(24)
      .clip(true)
      .margin({ bottom: 8 })
      .onLoad((): void => {
        if (this.renderDirectly === renderDirectly) {
          this.surfaceId = controller.getXComponentSurfaceId();
        }
      })
      .onDestroy((): void => {
        if (this.renderDirectly === renderDirectly) {
          this.surfaceId = '';
          player.stop();
        }
      })
  }

  @Builder
  private modeButton(): void {
    Button() {
      Column({ space: 4 }) {
        Text($r('app.string.choose_playback_mode'))
          .fontSize(14)
          .fontColor($r('app.color.player_secondary_text'))
        Text(this.modeLabel)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.player_text'))
          .textAlign(TextAlign.Center)
      }
    }
    .id('playbackMode')
    .buttonStyle(ButtonStyleMode.NORMAL)
    .enabled(!this.busy)
    .onClick((): void => {
      this.modeSheetOpen = true;
    })
    .bindSheet($$this.modeSheetOpen, this.modeSheet, {
      height: SheetSize.FIT_CONTENT,
      preferType: SheetType.CENTER,
      width: '92%',
      backgroundColor: $r('app.color.player_page'),
      dragBar: false,
      showClose: false
    })
    .backgroundColor($r('app.color.player_button'))
    .actionAppearance()
  }

  @Builder
  private playButton(): void {
    Button($r('app.string.play'))
      .id('play')
      .buttonStyle(ButtonStyleMode.NORMAL)
      .fontSize(18)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.player_text'))
      .enabled(!this.busy && this.surfaceId.length > 0)
      .onClick((): void => {
        this.sourceSheetOpen = true;
      })
      .bindSheet($$this.sourceSheetOpen, this.sourceSheet, {
        height: SheetSize.FIT_CONTENT,
        preferType: SheetType.CENTER,
        width: '92%',
        backgroundColor: $r('app.color.player_page'),
        dragBar: false,
        showClose: false
      })
      .backgroundColor($r('app.color.player_button'))
      .actionAppearance()
  }

  @Styles
  private actionAppearance(): void {
    .width('100%')
    .constraintSize({ minHeight: 72 })
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .border({ width: 1, color: $r('app.color.player_outline'), radius: 20 })
  }

  @Builder
  private modeSheet(): void {
    Column({ space: 12 }) {
      Text($r('app.string.playback_mode'))
        .fontSize(22)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.player_text'))
        .margin({ bottom: 4 })

      this.modeOption($r('app.string.async_direct_output'), false, true)
      this.modeOption($r('app.string.async_buffer'), false, false)
      this.modeOption($r('app.string.sync_direct_output'), true, true)
      this.modeOption($r('app.string.sync_buffer'), true, false)
    }
    .padding(24)
    .width('100%')
  }

  @Builder
  private modeOption(label: Resource, synchronous: boolean, renderDirectly: boolean): void {
    Button(label)
      .fontSize(18)
      .fontColor($r('app.color.player_text'))
      .buttonStyle(ButtonStyleMode.NORMAL)
      .backgroundColor(this.synchronous === synchronous && this.renderDirectly === renderDirectly ?
        $r('app.color.player_selected') : $r('app.color.player_button'))
      .onClick((): void => {
        this.modeLabel = label;
        this.synchronous = synchronous;
        // 解码器接管Surface的生产端。切换送显方式时创建新窗口。
        if (this.renderDirectly !== renderDirectly) {
          this.surfaceId = '';
          this.renderDirectly = renderDirectly;
        }
        this.modeSheetOpen = false;
      })
      .actionAppearance()
  }

  @Builder
  private sourceSheet(): void {
    Column({ space: 12 }) {
      Text($r('app.string.choose_video_source'))
        .fontSize(22)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.player_text'))
        .margin({ bottom: 4 })

      this.sourceOption($r('app.string.gallery'), true)
      this.sourceOption($r('app.string.files'), false)
    }
    .padding(24)
    .width('100%')
  }

  @Builder
  private sourceOption(label: Resource, gallery: boolean): void {
    Button(label)
      .buttonStyle(ButtonStyleMode.NORMAL)
      .fontSize(18)
      .fontColor($r('app.color.player_text'))
      .backgroundColor($r('app.color.player_button'))
      .onClick((): void => {
        this.sourceSheetOpen = false;
        void this.playFile(gallery);
      })
      .actionAppearance()
  }

  private async playFile(gallery: boolean): Promise<void> {
    const surfaceId: string = this.surfaceId;
    if (this.busy || surfaceId.length === 0) {
      return;
    }

    this.busy = true;
    let file: fileIo.File | undefined;
    let failed: boolean = false;
    let closed: boolean = true;
    try {
      const uri: string = await pickVideo(gallery);
      if (uri.length === 0 || this.surfaceId !== surfaceId) {
        return;
      }

      file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      const size: number = fileIo.statSync(file.fd).size;
      hilog.info(LOG_DOMAIN, LOG_TAG, 'Playback file is open');
      failed = !await player.play(file.fd, size, this.synchronous, this.renderDirectly, surfaceId);
    } catch (_error) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'Could not open or play selected video');
      failed = true;
    } finally {
      closed = this.closeFile(file);
      this.busy = false;
    }
    if ((!closed || failed) && this.surfaceId === surfaceId) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.play_failed') });
    }
  }

  private closeFile(file: fileIo.File | undefined): boolean {
    if (file === undefined) {
      return true;
    }

    try {
      fileIo.closeSync(file);
      return true;
    } catch (_error) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'Could not close playback file');
      return false;
    }
  }
}
