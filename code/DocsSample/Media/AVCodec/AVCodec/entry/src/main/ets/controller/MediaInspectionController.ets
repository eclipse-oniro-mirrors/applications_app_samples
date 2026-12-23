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
import { fileIo, picker } from '@kit.CoreFileKit';
import transcoder, { MediaInspectionResult } from 'libtranscoder.so';
import { MediaFileActivity } from '../model/MediaFileActivity';
import { MediaDocumentExport } from './MediaDocumentExport';
import { PlaybackUriAccessController } from './PlaybackUriAccessController';
import { TranscodeFileCloser } from './TranscodeFileCloser';

export class MediaInspectionController {
  static async inspect(context: common.Context, uri: string, inspect: (fd: number) => Promise<MediaInspectionResult>):
    Promise<MediaInspectionResult> {
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error('Media cleanup requires an application restart');
    }
    await PlaybackUriAccessController.prepare(uri, context);
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error('Media cleanup requires an application restart');
    }
    let file: fileIo.File | undefined;
    let closed: boolean = true;
    let result: MediaInspectionResult;
    try {
      file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      result = await inspect(file.fd);
    } finally {
      closed = await TranscodeFileCloser.close(file, 'media.inspection.close');
    }
    if (!closed || result.cleanupUnconfirmed) {
      result.cleanupUnconfirmed = true;
      MediaFileActivity.blockUnconfirmedCleanup();
    }
    return result;
  }

  static async inspectRecording(context: common.Context, uri: string): Promise<MediaInspectionResult> {
    return await MediaInspectionController.inspect(context, uri,
      (fd: number): Promise<MediaInspectionResult> => transcoder.inspectRecordingFrames(fd));
  }

  static async saveCsv(context: common.Context, report: string): Promise<boolean> {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = ['avcodec-samples.csv'];
    const targets: string[] = await new picker.DocumentViewPicker(context).save(options);
    return targets.length > 0 && await MediaDocumentExport.writeText(targets[0], report);
  }
}
