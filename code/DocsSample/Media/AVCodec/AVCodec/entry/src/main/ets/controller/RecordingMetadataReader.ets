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
import { media } from '@kit.MediaKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { LocalizedText } from '../common/LocalizedText';
import { MediaFileActivity } from '../model/MediaFileActivity';
import { RecordingOutputCheck, RecordingOutputExpectation, RecordingOutputMetadata,
  RecordingOutputValidation } from '../model/RecordingOutputValidation';
import { MediaSourceCleanup, MediaSourceCleanupResult, MediaSourceResources } from './MediaSourceCleanup';

const METADATA_TIMEOUT_MS: number = 3000;

interface RecordingMetadataInspection {
  actual?: RecordingOutputMetadata;
  readError: string;
  cleanup: MediaSourceCleanupResult;
}

export class RecordingMetadataReader {
  static async read(uri: string, label: string): Promise<string> {
    if (uri.length === 0) { return ''; }
    const result: RecordingMetadataInspection = await RecordingMetadataReader.inspect(uri);
    const error: string = RecordingMetadataReader.describeFailure(result);
    if (error.length === 0 && result.actual !== undefined) {
      return label + ': ' + RecordingMetadataReader.values(result.actual);
    }
    return label + ': ' + LocalizedText.get($r('app.string.rec_result_metadata_unavailable')) + ' · ' + error;
  }

  static async validate(uri: string, secondary: boolean, expected: RecordingOutputExpectation,
    closed: boolean): Promise<RecordingOutputCheck> {
    if (!closed) {
      return RecordingOutputValidation.compare(uri, secondary, expected, undefined, 'Output file close failed');
    }
    const result: RecordingMetadataInspection = await RecordingMetadataReader.inspect(uri);
    return RecordingOutputValidation.compare(uri, secondary, expected, result.actual,
      RecordingMetadataReader.describeFailure(result));
  }

  static describe(checks: RecordingOutputCheck[]): string {
    return checks.map((check: RecordingOutputCheck): string => {
      const label: string = LocalizedText.get(check.secondary ? $r('app.string.recorder_secondary') :
        $r('app.string.recorder_primary'));
      const status: string = LocalizedText.get(check.status === 'matched' ? $r('app.string.rec_check_matched') :
        (check.status === 'different' ? $r('app.string.rec_check_different') : $r('app.string.rec_check_unavailable')));
      const expected = check.expected;
      return label + ': ' + status + '\n' + LocalizedText.get($r('app.string.rec_check_expected')) + ': ' +
        RecordingMetadataReader.values(expected) + '\n' + LocalizedText.get($r('app.string.rec_check_actual')) + ': ' +
        (check.actual === undefined ? '--' : RecordingMetadataReader.values(check.actual)) +
        (check.differences.length > 0 ? '\n' + check.differences.join(', ') : '') +
        (check.error.length > 0 ? '\n' + check.error : '');
    }).join('\n');
  }

  private static values(data: RecordingOutputMetadata): string {
    return data.width + ' x ' + data.height + ' · ' + data.durationMs.toFixed(0) + ' ms · ' +
      data.fileBytes + ' B · audio=' + (data.hasAudio === undefined ? '--' : data.hasAudio);
  }

  private static describeFailure(result: RecordingMetadataInspection): string {
    if (result.cleanup === 'released') {
      return result.readError;
    }
    const message: string = LocalizedText.get($r('app.string.rec_result_metadata_cleanup_unconfirmed'));
    return result.readError.length === 0 ? message : result.readError + '\n' + message;
  }

  private static async inspect(uri: string): Promise<RecordingMetadataInspection> {
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      return { readError: LocalizedText.get($r('app.string.rec_result_metadata_cleanup_unconfirmed')),
        cleanup: 'released' };
    }
    const resources: MediaSourceResources = {};
    const result: RecordingMetadataInspection = { readError: '', cleanup: 'released' };
    try {
      if (!canIUse('SystemCapability.Multimedia.Media.AVMetadataExtractor')) {
        throw new Error('Metadata extractor unavailable');
      }
      // 使用独立fd，不与Native Muxer或播放器共享；只在文件关闭后读取成品。
      const file: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      resources.file = file;
      const stat: fileIo.Stat = await fileIo.stat(file.fd);
      const extractor: media.AVMetadataExtractor = await media.createAVMetadataExtractor();
      resources.reader = extractor;
      extractor.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
      const metadata: media.AVMetadata | undefined = deviceInfo.sdkApiVersion >= 26 ?
        await extractor.fetchMetadataWithTimeout(METADATA_TIMEOUT_MS) : await extractor.fetchMetadata();
      if (metadata === undefined) { throw new Error('Metadata unavailable'); }
      const audio: string = String(metadata.hasAudio ?? '').trim().toLowerCase();
      const singleVideoTrack: boolean = Number(metadata.trackCount) === 1 &&
        String(metadata.hasVideo ?? '').toLowerCase() === 'yes';
      result.actual = { width: RecordingMetadataReader.number(metadata.videoWidth),
        height: RecordingMetadataReader.number(metadata.videoHeight),
        durationMs: RecordingMetadataReader.number(metadata.duration), fileBytes: stat.size,
        hasAudio: ['yes', 'true', '1'].includes(audio) ? true :
          (['no', 'false', '0'].includes(audio) || (audio.length === 0 && singleVideoTrack) ? false : undefined) };
    } catch (error) {
      const failure: BusinessError = error as BusinessError;
      result.readError = failure?.code === undefined ? String(error) : `${String(error)} (code=${failure.code})`;
    } finally {
      result.cleanup = await MediaSourceCleanup.close(resources, 'recording.metadata');
    }
    return result;
  }

  private static number(text: string | undefined): number {
    const parsed: number = Number(text);
    return Number.isFinite(parsed) && parsed > 0 ? parsed : 0;
  }
}
