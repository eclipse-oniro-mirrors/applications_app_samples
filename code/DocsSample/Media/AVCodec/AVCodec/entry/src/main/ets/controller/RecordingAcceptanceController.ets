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
import { MediaInspectionResult } from 'libtranscoder.so';
import { LocalizedText } from '../common/LocalizedText';
import { MediaFileActivity } from '../model/MediaFileActivity';
import { MediaInspectionController } from './MediaInspectionController';
import { RecordingResultInfo } from './RecordingSessionController';

interface RecordingAcceptanceFile {
  segment: number;
  secondary: boolean;
  uri: string;
}

export class RecordingAcceptanceController {
  private static files(result: RecordingResultInfo): RecordingAcceptanceFile[] {
    const segments = result.segments;
    if (segments === undefined || segments.length === 0) {
      return [{ segment: 1, secondary: false, uri: result.primaryUri },
        { segment: 1, secondary: true, uri: result.secondaryUri }];
    }
    const files: RecordingAcceptanceFile[] = [];
    for (let index: number = 0; index < segments.length; ++index) {
      files.push({ segment: index + 1, secondary: false, uri: segments[index].uri });
      files.push({ segment: index + 1, secondary: true, uri: segments[index].secondaryUri });
    }
    return files;
  }

  static async run(context: common.Context, result: RecordingResultInfo, cancelled: () => boolean,
    onResult: (text: string) => void): Promise<void> {
    if (!MediaFileActivity.beginTranscode()) {
      onResult(LocalizedText.get(MediaFileActivity.isCleanupUnconfirmed() ?
        $r('app.string.transcode_close_unconfirmed') : $r('app.string.dump_wait_export')));
      return;
    }
    try {
      for (const file of RecordingAcceptanceController.files(result)) {
        if (cancelled() || MediaFileActivity.isCleanupUnconfirmed()) {
          return;
        }
        if (file.uri.length === 0) {
          continue;
        }
        const text: string = await RecordingAcceptanceController.inspect(context, file);
        if (!cancelled()) {
          onResult(text);
        }
      }
    } finally {
      MediaFileActivity.endTranscode();
    }
  }

  private static async inspect(context: common.Context, file: RecordingAcceptanceFile): Promise<string> {
    const segment: string = LocalizedText.get($r('app.string.rec_segments_number'));
    const role: string = LocalizedText.get(file.secondary ?
      $r('app.string.recorder_secondary') : $r('app.string.recorder_primary'));
    const label: string = `${segment} ${file.segment} · ${role}`;
    try {
      const result: MediaInspectionResult = await MediaInspectionController.inspectRecording(context, file.uri);
      const state: string = LocalizedText.get(result.cleanupUnconfirmed ? $r('app.string.transcode_close_unconfirmed') :
        (result.code === 0 ? $r('app.string.recording_acceptance_passed') :
          $r('app.string.recording_acceptance_failed')));
      return `${label} · ${state}\n${result.text}`.trimEnd();
    } catch (_error) {
      return `${label} · ${LocalizedText.get($r('app.string.recording_acceptance_failed'))}`;
    }
  }
}
