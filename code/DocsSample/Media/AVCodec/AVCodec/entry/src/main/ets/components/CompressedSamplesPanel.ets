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

import transcoder, { MediaInspectionResult } from 'libtranscoder.so';
import { LocalizedText } from '../common/LocalizedText';
import { MediaInspectionController } from '../controller/MediaInspectionController';
import { MediaFileActivity } from '../model/MediaFileActivity';

const US_PER_MS: number = 1000;

@Component
export struct CompressedSamplesPanel {
  @Prop @Watch('resetReport') public sourceUri: string = '';
  @Prop public trackCount: number = 0;
  @State private track: number = 0;
  @State private startMs: string = '0';
  @State private endMs: string = '3000';
  @State private report: string = '';
  @State private notice: string = '';
  @State private busy: boolean = false;
  private generation: number = 0;

  aboutToDisappear(): void {
    ++this.generation;
  }

  private resetReport(): void {
    ++this.generation;
    this.track = 0;
    this.clearReport();
  }

  private clearReport(): void {
    this.report = '';
    this.notice = '';
  }

  private tracks(): SelectOption[] {
    const choices: SelectOption[] = [];
    for (let index: number = 0; index < this.trackCount; ++index) {
      choices.push({ value: index.toString() });
    }
    return choices;
  }

  private async inspect(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    const start: number = Number(this.startMs) * US_PER_MS;
    const end: number = Number(this.endMs) * US_PER_MS;
    if (context === undefined || this.busy || this.sourceUri.length === 0) {
      return;
    }
    if (this.startMs.trim().length === 0 || this.endMs.trim().length === 0 ||
      !Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start < 0 || end <= start) {
      this.notice = LocalizedText.get($r('app.string.samples_bad_range'));
      return;
    }
    const request: number = ++this.generation;
    const track: number = this.track;
    this.busy = true;
    this.clearReport();
    try {
      const result: MediaInspectionResult = await MediaInspectionController.inspect(context, this.sourceUri,
        (fd: number): Promise<MediaInspectionResult> => transcoder.inspectCompressedSamples(fd, track, start, end));
      if (request !== this.generation) {
        return;
      }
      this.report = result.text;
      if (result.cleanupUnconfirmed) {
        this.notice = LocalizedText.get($r('app.string.transcode_close_unconfirmed'));
      } else if (result.code !== 0) {
        this.notice = LocalizedText.format($r('app.string.samples_failed_code'), result.code.toString());
      } else if (result.limited) {
        this.notice = LocalizedText.get($r('app.string.samples_partial'));
      }
    } catch (_error) {
      if (request === this.generation) {
        this.notice = LocalizedText.get($r('app.string.samples_failed'));
      }
    } finally {
      this.busy = false;
    }
  }

  private async exportCsv(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (context === undefined || this.busy || this.report.length === 0) {
      return;
    }
    this.busy = true;
    const request: number = this.generation;
    try {
      const saved: boolean = await MediaInspectionController.saveCsv(context, this.report);
      if (request === this.generation && (saved || MediaFileActivity.isCleanupUnconfirmed())) {
        this.notice = LocalizedText.get(saved ? $r('app.string.samples_csv_saved') :
          $r('app.string.transcode_close_unconfirmed'));
      }
    } catch (_error) {
      if (request === this.generation) {
        this.notice = LocalizedText.get(MediaFileActivity.isCleanupUnconfirmed() ?
          $r('app.string.transcode_close_unconfirmed') : $r('app.string.samples_csv_failed'));
      }
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 8 }) {
      Text($r('app.string.samples_title'))
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
      Row({ space: 8 }) {
        Text($r('app.string.samples_track'))
        Select(this.tracks())
          .selected(this.track)
          .enabled(!this.busy)
          .onSelect((index: number): void => {
            this.track = index;
            this.clearReport();
          })
      }
      Text($r('app.string.samples_start'))
      TextInput({ text: this.startMs })
        .type(InputType.Number)
        .enabled(!this.busy)
        .onChange((value: string): void => {
          this.startMs = value;
          this.clearReport();
        })
      Text($r('app.string.samples_end'))
      TextInput({ text: this.endMs })
        .type(InputType.Number)
        .enabled(!this.busy)
        .onChange((value: string): void => {
          this.endMs = value;
          this.clearReport();
        })
      Row({ space: 8 }) {
        Button($r('app.string.samples_read'))
          .enabled(!this.busy)
          .onClick((): void => { void this.inspect(); })
        Button($r('app.string.samples_csv'))
          .enabled(!this.busy && this.report.length > 0)
          .onClick((): void => { void this.exportCsv(); })
      }
      if (this.notice.length > 0) {
        Text(this.notice)
          .fontSize(13)
      }
      if (this.report.length > 0) {
        Text(this.report)
          .fontFamily('monospace')
          .fontSize(12)
          .width('100%')
      }
    }
    .width('100%')
    .padding(14)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(Color.White)
    .borderRadius(8)
  }
}
