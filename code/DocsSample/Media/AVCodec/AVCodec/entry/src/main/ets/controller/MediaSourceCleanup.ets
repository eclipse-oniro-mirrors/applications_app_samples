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

import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import Logger from '../common/utils/Logger';
import { MediaFileActivity } from '../model/MediaFileActivity';
import { TranscodeFileCloser } from './TranscodeFileCloser';

export interface MediaSourceResources {
  file?: fileIo.File;
  reader?: media.AVImageGenerator | media.AVMetadataExtractor;
}

export type MediaSourceCleanupResult = 'released' | 'reader.release' | 'file.close';

export class MediaSourceCleanup {
  private static readonly retained: MediaSourceResources[] = [];

  static async close(resources: MediaSourceResources, stage: string): Promise<MediaSourceCleanupResult> {
    if (resources.reader !== undefined) {
      try {
        await resources.reader.release();
      } catch (error) {
        // 读取组件可能仍借用fd，保留两者直至进程退出。
        MediaSourceCleanup.retained.push(resources);
        MediaFileActivity.blockUnconfirmedCleanup();
        const failure: BusinessError = error as BusinessError;
        Logger.error('MediaSource', `Reader release is unconfirmed, stage=${stage}, code=${failure?.code ?? 'unknown'}`);
        return 'reader.release';
      }
    }
    const closed: boolean = await TranscodeFileCloser.close(resources.file, `${stage}.close`);
    return closed ? 'released' : 'file.close';
  }
}
