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

import recorder from 'librecorder.so';
import type { RecorderDiagnostics, RecorderTimelineEvent } from 'librecorder.so';
import { RecordingResultInfo } from '../../controller/RecordingSessionController';
import { LocalizedText } from '../../common/LocalizedText';
import { RecordingMetadataReader } from '../../controller/RecordingMetadataReader';
import { RecordingSegmentInfo } from '../../model/RecordingHistoryModel';
import { RecordingAcceptanceController } from '../../controller/RecordingAcceptanceController';

const CAMERA_RELEASE_REFRESH_MS: number = 1000;
const SEGMENTS_PER_PAGE: number = 20;

@Entry
@Component
struct RecordingResult {
  @State private result: RecordingResultInfo | undefined = undefined;
  @State private fileMetadata: string = '';
  @State private segmentPage: number = 0;
  @State private cameraReleaseState: 'waiting' | 'released' | 'failed' = 'released';
  @State private accepting: boolean = false;
  @State private acceptance: string[] = [];
  private cancelAcceptance: boolean = false;
  private alive: boolean = true;
  private releaseTimer: number = -1;

  aboutToAppear(): void {
    this.alive = true;
    void this.load();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.cancelAcceptance = true;
    this.stopCameraReleaseRefresh();
  }

  private async load(): Promise<void> {
    const params = this.getUIContext().getRouter().getParams() as RecordingResultInfo;
    const context = this.getUIContext().getHostContext();
    this.segmentPage = 0;
    this.result = params;
    this.cameraReleaseState = params.cameraCleanupPending === true ? 'failed' : 'released';
    if (params.cameraReleaseSessionId !== undefined) {
      this.cameraReleaseState = 'waiting';
      const sessionId: string = params.cameraReleaseSessionId;
      this.releaseTimer = setInterval((): void => this.refreshCameraRelease(sessionId), CAMERA_RELEASE_REFRESH_MS);
      this.refreshCameraRelease(sessionId);
    }
    if (params.validation !== undefined) {
      this.fileMetadata = RecordingMetadataReader.describe(params.validation);
      return;
    }
    if (context === undefined) { return; }
    const metadata: string[] = await Promise.all([
      RecordingMetadataReader.read(params.primaryUri, LocalizedText.get($r('app.string.recorder_primary'))),
      RecordingMetadataReader.read(params.secondaryUri, LocalizedText.get($r('app.string.recorder_secondary')))
    ]);
    if (this.alive) {
      this.fileMetadata = metadata.filter((line: string): boolean => line.length > 0).join(String.fromCharCode(10));
    }
  }

  private stopCameraReleaseRefresh(): void {
    if (this.releaseTimer >= 0) {
      clearInterval(this.releaseTimer);
      this.releaseTimer = -1;
    }
  }

  private refreshCameraRelease(sessionId: string): void {
    const diagnostics: RecorderDiagnostics = recorder.getDiagnostics();
    if (diagnostics.sessionId !== sessionId ||
      diagnostics.timeline.some((event: RecorderTimelineEvent): boolean => event.stage === 'camera.released')) {
      this.cameraReleaseState = 'released';
    } else if (diagnostics.timeline.some((event: RecorderTimelineEvent): boolean =>
      event.stage === 'camera.release_unconfirmed')) {
      this.cameraReleaseState = 'failed';
    }
    if (this.cameraReleaseState !== 'waiting') { this.stopCameraReleaseRefresh(); }
  }

  private async acceptFiles(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    const result: RecordingResultInfo | undefined = this.result;
    if (context === undefined || result === undefined || this.accepting || result.cleanupPending === true ||
      this.cameraReleaseState !== 'released') {
      return;
    }
    this.accepting = true;
    this.cancelAcceptance = false;
    this.acceptance = [];
    try {
      await RecordingAcceptanceController.run(context, result, (): boolean => this.cancelAcceptance,
        (text: string): void => { this.acceptance.push(text); });
    } finally {
      this.accepting = false;
    }
  }

  private play(uri: string): void {
    if (uri.length === 0 || this.cameraReleaseState !== 'released') { return; }
    AppStorage.setOrCreate('recordingResultPlayback', uri);
    this.getUIContext().getRouter().back({ url: 'pages/Index' });
  }

  private segmentPageCount(): number {
    return Math.ceil((this.result?.segments?.length ?? 0) / SEGMENTS_PER_PAGE);
  }

  @Builder
  private segmentList(): void {
    Text($r('app.string.rec_segments_group')).fontSize(16)
    if (this.segmentPageCount() > 1) {
      Row({ space: 8 }) {
        Button($r('app.string.rec_segments_previous_page')).fontSize(12)
          .enabled(this.segmentPage > 0)
          .onClick((): void => { this.segmentPage--; })
        Text(LocalizedText.format($r('app.string.rec_segments_page_number'),
          (this.segmentPage + 1).toString(), this.segmentPageCount().toString())).fontSize(12)
        Button($r('app.string.rec_segments_next_page')).fontSize(12)
          .enabled(this.segmentPage + 1 < this.segmentPageCount())
          .onClick((): void => { this.segmentPage++; })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
    }
    ForEach(this.result?.segments?.slice(this.segmentPage * SEGMENTS_PER_PAGE,
      (this.segmentPage + 1) * SEGMENTS_PER_PAGE) ?? [],
      (segment: RecordingSegmentInfo, index: number): void => {
        this.segmentRow(segment, this.segmentPage * SEGMENTS_PER_PAGE + index + 1)
      }, (segment: RecordingSegmentInfo): string => segment.sessionId)
  }

  @Builder
  private segmentRow(segment: RecordingSegmentInfo, numberInGroup: number): void {
    Column({ space: 4 }) {
      Text(LocalizedText.get($r('app.string.rec_segments_number')) + ' ' + numberInGroup +
        ' · ' + segment.durationSeconds.toFixed(1) + ' s').fontSize(13)
      Text(segment.title).fontSize(12).width('100%')
      Text(segment.complete ? $r('app.string.rec_result_complete') :
        $r('app.string.rec_result_partial')).fontSize(12)
      if (segment.validation !== undefined) {
        Text(RecordingMetadataReader.describe(segment.validation)).fontSize(12).width('100%')
      }
      Row({ space: 8 }) {
        Button($r('app.string.rec_result_primary')).fontSize(12)
          .enabled(segment.uri.length > 0 && this.cameraReleaseState === 'released')
          .onClick((): void => this.play(segment.uri))
        if (segment.secondaryUri.length > 0) {
          Button($r('app.string.rec_result_secondary')).fontSize(12)
            .enabled(this.cameraReleaseState === 'released')
            .onClick((): void => this.play(segment.secondaryUri))
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(8)
    .backgroundColor(Color.White)
  }

  build() {
    Column({ space: 12 }) {
      Text($r('app.string.rec_result_title')).fontSize(24).fontWeight(FontWeight.Bold).width('100%')
      Scroll() {
        Column({ space: 12 }) {
          if (this.result !== undefined) {
            Text(this.result.title).fontSize(17).width('100%')
            Text(new Date(this.result.recordedAt).toLocaleString() + ' · ' + this.result.durationSeconds.toFixed(1) + ' s')
              .fontSize(12).width('100%')
            Text(this.result.complete === false ? $r('app.string.rec_result_partial') :
              $r('app.string.rec_result_complete')).width('100%')
            if (this.result.historySaved === false) {
              Text($r('app.string.recorder_history_unsaved')).fontSize(13).fontColor('#B54708').width('100%')
            }
            if (this.result.cleanupPending === true) {
              Text($r('app.string.recorder_close_unconfirmed')).fontSize(13).fontColor('#B42318').width('100%')
            }
            if (this.cameraReleaseState === 'waiting') {
              Text($r('app.string.recorder_waiting_camera_release')).fontSize(13).fontColor('#B54708').width('100%')
            } else if (this.cameraReleaseState === 'failed') {
              Text($r('app.string.recorder_camera_release_unconfirmed'))
                .fontSize(13)
                .fontColor('#B42318')
                .width('100%')
            }
            Text(this.fileMetadata || LocalizedText.get($r('app.string.rec_result_metadata_unavailable')))
              .fontSize(13).width('100%')
            Text($r('app.string.rec_result_metadata_note')).fontSize(12).fontColor('#667085').width('100%')
            if (this.result.primaryUri.length > 0 || this.result.secondaryUri.length > 0 ||
              (this.result.segments?.length ?? 0) > 0) {
              Button(this.accepting ? $r('app.string.recording_acceptance_cancel') :
                $r('app.string.recording_acceptance_run'))
                .enabled(this.result.cleanupPending !== true && this.cameraReleaseState === 'released')
                .onClick((): void => {
                  if (this.accepting) {
                    this.cancelAcceptance = true;
                  } else {
                    void this.acceptFiles();
                  }
                })
              if (this.acceptance.length > 0) {
                Text(this.acceptance.join('\n'))
                  .fontSize(12)
                  .width('100%')
              }
            }
            if ((this.result.segments?.length ?? 0) > 1) {
              this.segmentList()
            }
            Flex({ wrap: FlexWrap.Wrap }) {
              Button($r('app.string.rec_result_primary')).margin(4).fontSize(13)
                .enabled(this.result.primaryUri.length > 0 && this.cameraReleaseState === 'released')
                .onClick((): void => this.play(this.result?.primaryUri ?? ''))
              if (this.result.secondaryUri.length > 0) {
                Button($r('app.string.rec_result_secondary')).margin(4).fontSize(13)
                  .enabled(this.cameraReleaseState === 'released')
                  .onClick((): void => this.play(this.result?.secondaryUri ?? ''))
              }
            }.width('100%')
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).width('100%')
      Button($r('app.string.rec_result_back')).onClick((): void => { this.getUIContext().getRouter().back(); })
    }.width('100%').height('100%').padding(20).backgroundColor('#F5F7FA')
  }
}
