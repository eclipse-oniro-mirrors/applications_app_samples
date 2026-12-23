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
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import Logger from '../common/utils/Logger';
import { MediaFileActivity } from './MediaFileActivity';

export interface MediaPartialFile { name: string; bytes: number; }
export interface MediaPartialCleanup { removed: number; failed: number; }

export class MediaRecoveryFiles {
  static async list(context: common.Context): Promise<MediaPartialFile[]> {
    try {
      const directory: string = context.filesDir + '/transcodes';
      if (!await fileIo.access(directory)) { return []; }
      const stat: fileIo.Stat = await fileIo.lstat(directory);
      if (!stat.isDirectory() || stat.isSymbolicLink()) { throw new Error('Unsafe recovery directory'); }
      const result: MediaPartialFile[] = [];
      for (const name of await fileIo.listFile(directory)) {
        if (!/^transcoded_[0-9]+[.]mp4[.]part$/.test(name)) { continue; }
        const entry: fileIo.Stat = await fileIo.lstat(directory + '/' + name);
        if (entry.isFile() && !entry.isSymbolicLink()) { result.push({ name: name, bytes: entry.size }); }
      }
      return result;
    } catch (error) {
      throw new Error('List partial files: ' + (error as Error).message + ' / ' + JSON.stringify(error));
    }
  }

  static async clear(context: common.Context): Promise<MediaPartialCleanup> {
    if (!MediaFileActivity.beginCleanup()) { throw new Error('A media task still owns its output files'); }
    try {
      return await MediaRecoveryFiles.removeOrphans(`${context.filesDir}/transcodes`, false);
    } finally { MediaFileActivity.endCleanup(); }
  }

  // 调用方持有清理租约。待发布视频及其报告由转码历史管理。
  static async removeOrphans(directory: string, includeReports: boolean): Promise<MediaPartialCleanup> {
    const result: MediaPartialCleanup = { removed: 0, failed: 0 };
    if (!await fileIo.access(directory)) { return result; }
    const stat: fileIo.Stat = await fileIo.lstat(directory);
    if (!stat.isDirectory() || stat.isSymbolicLink()) { throw new Error('Unsafe cleanup directory'); }
    const names: Set<string> = new Set<string>(await fileIo.listFile(directory));
    for (const name of names) {
      if (!MediaRecoveryFiles.isOrphan(name, names, includeReports)) { continue; }
      const path: string = `${directory}/${name}`;
      try {
        const entry: fileIo.Stat = await fileIo.lstat(path);
        if (entry.isFile() && !entry.isSymbolicLink()) {
          await fileIo.unlink(path);
          result.removed++;
        }
      } catch (error) {
        const failure: BusinessError = error as BusinessError;
        Logger.warn('MediaRecovery', `Remove unfinished transcode file failed, code=${failure?.code ?? 'unknown'}`);
        result.failed++;
      }
    }
    return result;
  }

  static isOrphan(name: string, files: Set<string>, includeReports: boolean): boolean {
    if (/^transcoded_[0-9]+[.]mp4[.]part$/.test(name)) { return true; }
    if (!includeReports || !/^transcoded_[0-9]+[.]json[.]pending$/.test(name)) { return false; }
    const id: string = name.substring(0, name.indexOf('.'));
    return !files.has(`${id}.mp4.pending`) && (!files.has(`${id}.mp4`) || files.has(`${id}.json`));
  }
}
