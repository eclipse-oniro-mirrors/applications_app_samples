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

import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { LocalizedText } from '../common/LocalizedText';
import Logger from '../common/utils/Logger';
import { MediaFileActivity } from '../model/MediaFileActivity';
import { MediaFileWriter } from '../model/MediaFileWriter';
import { TranscodeFileCloser } from './TranscodeFileCloser';

export class MediaDocumentExport {
  private static activeDestinations: Set<string> = new Set<string>();

  static claimDestination(destination: string): void {
    if (MediaDocumentExport.activeDestinations.has(destination)) {
      throw new Error(LocalizedText.get($r('app.string.media_export_target_busy')));
    }
    MediaDocumentExport.activeDestinations.add(destination);
  }

  static releaseDestination(destination: string): void {
    MediaDocumentExport.activeDestinations.delete(destination);
  }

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
    MediaDocumentExport.claimDestination(destination);
    let target: fileIo.File | undefined;
    let closed: boolean = false;
    try {
      target = await fileIo.open(destination, fileIo.OpenMode.WRITE_ONLY);
      await MediaDocumentExport.checkDestination(target);
      await MediaDocumentExport.writeEmptyTarget(target.fd, content);
    } finally {
      try {
        closed = await TranscodeFileCloser.close(target, 'document.export.close');
      } finally {
        MediaDocumentExport.releaseDestination(destination);
      }
    }
    return closed;
  }

  private static async writeTarget(fd: number, write: () => Promise<void>): Promise<void> {
    try {
      await write();
      await fileIo.fsync(fd);
    } catch (error) {
      try {
        await fileIo.truncate(fd, 0);
        await fileIo.fsync(fd);
      } catch (rollbackError) {
        const failure: Error = error as Error;
        const rollback: BusinessError = rollbackError as BusinessError;
        Logger.warn('MediaFiles', `Report export rollback failed, code=${rollback?.code ?? 'unknown'}`);
        throw new Error((failure?.message || String(error)) + ' · ' +
          LocalizedText.get($r('app.string.media_export_incomplete')));
      }
      throw error as Error;
    }
  }

  private static async writeEmptyTarget(fd: number, content: string): Promise<void> {
    await MediaDocumentExport.writeTarget(fd, async (): Promise<void> => {
      await MediaFileWriter.writeAll(fd, content);
    });
  }

  private static async writeAllBytes(fd: number, content: ArrayBuffer): Promise<void> {
    await MediaDocumentExport.writeTarget(fd, async (): Promise<void> => {
      const bytes: Uint8Array = new Uint8Array(content);
      let written: number = 0;
      while (written < bytes.length) {
        const count: number = await fileIo.write(fd, bytes.slice(written).buffer);
        if (count <= 0) {
          throw new Error('Short image write');
        }
        written += count;
      }
    });
  }

  static async writeBytes(destination: string, content: ArrayBuffer): Promise<boolean> {
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error(LocalizedText.get($r('app.string.transcode_close_unconfirmed')));
    }
    MediaDocumentExport.claimDestination(destination);
    let target: fileIo.File | undefined;
    let closed: boolean = false;
    try {
      target = await fileIo.open(destination, fileIo.OpenMode.WRITE_ONLY);
      await MediaDocumentExport.checkDestination(target);
      await MediaDocumentExport.writeAllBytes(target.fd, content);
    } finally {
      try {
        closed = await TranscodeFileCloser.close(target, 'document.export.close');
      } finally {
        MediaDocumentExport.releaseDestination(destination);
      }
    }
    return closed;
  }
}
