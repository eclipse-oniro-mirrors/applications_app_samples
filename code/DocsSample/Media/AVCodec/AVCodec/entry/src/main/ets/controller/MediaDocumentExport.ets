/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { fileIo } from '@kit.CoreFileKit';
import { LocalizedText } from '../common/LocalizedText';
import { MediaFileActivity } from '../model/MediaFileActivity';
import { MediaFileWriter } from '../model/MediaFileWriter';
import { TranscodeFileCloser } from './TranscodeFileCloser';

export class MediaDocumentExport {
  static async checkDestination(file: fileIo.File): Promise<void> {
    const stat: fileIo.Stat = await fileIo.stat(file.fd);
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error(LocalizedText.get($r('app.string.transcode_close_unconfirmed')));
    }
    // 保存选择器只授权目标URI，无法在同一目录创建临时文件并替换目标。
    if (!stat.isFile() || stat.size !== 0) {
      throw new Error(LocalizedText.get($r('app.string.media_export_target_has_contents')));
    }
  }

  static async writeText(destination: string, content: string): Promise<boolean> {
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error(LocalizedText.get($r('app.string.transcode_close_unconfirmed')));
    }
    const target: fileIo.File = await fileIo.open(destination, fileIo.OpenMode.WRITE_ONLY);
    let closed: boolean = false;
    try {
      await MediaDocumentExport.checkDestination(target);
      await MediaFileWriter.writeAll(target.fd, content);
      await fileIo.fsync(target.fd);
    } finally {
      closed = await TranscodeFileCloser.close(target, 'document.export.close');
    }
    return closed;
  }
}
