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
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0xD000;
const TAG: string = '[Sample_avcodecsample_videorecorder]';

export enum SaveResult {
  SAVED,
  CANCELLED,
  FAILED
}

export class RecorderOutputController {
  private readonly fileName: string;
  private readonly path: string;
  private file: fileIo.File | undefined;

  constructor(context: common.UIAbilityContext) {
    this.fileName = `Recording_${Date.now()}.mp4`;
    this.path = `${context.cacheDir}/${this.fileName}`;
  }

  public open(): number {
    try {
      const file: fileIo.File = fileIo.openSync(
        this.path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      this.file = file;
      return file.fd;
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Open temporary recording failed');
      return -1;
    }
  }

  public close(): boolean {
    if (this.file === undefined) {
      return true;
    }
    const file: fileIo.File = this.file;
    this.file = undefined;
    return this.closeFile(file);
  }

  public async save(context: common.UIAbilityContext): Promise<SaveResult> {
    try {
      const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      options.newFileNames = [this.fileName];
      const destinations: string[] = await new picker.DocumentViewPicker(context).save(options);
      if (destinations.length === 0) {
        return SaveResult.CANCELLED;
      }
      return await this.copyTo(destinations[0]) ? SaveResult.SAVED : SaveResult.FAILED;
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Save location selection failed');
      return SaveResult.FAILED;
    }
  }

  private async copyTo(destination: string): Promise<boolean> {
    let target: fileIo.File | undefined;
    let copied: boolean = false;
    let closed: boolean = true;
    try {
      target = await fileIo.open(destination, fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      await fileIo.copyFile(this.path, target.fd);
      copied = true;
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Writing MP4 to selected location failed');
    } finally {
      if (target !== undefined) {
        closed = this.closeFile(target);
      }
    }
    return copied && closed;
  }

  private closeFile(file: fileIo.File): boolean {
    try {
      fileIo.closeSync(file);
      return true;
    } catch (_error) {
      hilog.error(DOMAIN, TAG, 'Close recording file failed');
      return false;
    }
  }

  public discard(): void {
    try {
      if (fileIo.accessSync(this.path)) {
        fileIo.unlinkSync(this.path);
      }
    } catch (_error) {
      hilog.warn(DOMAIN, TAG, 'Remove temporary recording failed');
    }
  }
}
