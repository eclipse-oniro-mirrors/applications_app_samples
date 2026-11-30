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

import { TranscodeFilesModel, TranscodeHistoryEntry, TranscodeHistorySource, TranscodeStorageSummary } from
  '../model/TranscodeFilesModel';
import Logger from '../common/utils/Logger';

type StorageUsageState = 'idle' | 'loading' | 'ready' | 'failed';

@Observed
export class TranscodeHistoryController {
  public entries: TranscodeHistoryEntry[] = [];
  public hasMore: boolean = false;
  public loading: boolean = false;
  public storageBytes: number = 0;
  public orphanCount: number = 0;
  public storageState: StorageUsageState = 'idle';
  public storageUpdatedAt: number = 0;
  private offset: number = 0;
  private catalog: TranscodeHistorySource[] | undefined = undefined;
  private revision: number = 0;
  private storageRevision: number = 0;
  private disposed: boolean = false;

  activate(): void { this.disposed = false; }
  invalidate(): void {
    ++this.revision;
    ++this.storageRevision;
    this.loading = false;
    this.storageState = 'idle';
  }
  dispose(): void { this.disposed = true; this.invalidate(); }

  // 先更新已显示的记录，后续分页刷新失败时仍保留删除后的状态。
  reconcileEntry(id: string, entry: TranscodeHistoryEntry | undefined): void {
    const current: number = this.entries.findIndex((item: TranscodeHistoryEntry): boolean => item.id === id);
    if (current < 0) {
      return;
    }
    const entries: TranscodeHistoryEntry[] = this.entries.slice();
    if (entry === undefined) {
      entries.splice(current, 1);
    } else {
      entries[current] = entry;
    }
    this.entries = entries;
  }

  async load(directory: string, more: boolean = false): Promise<void> {
    if (this.disposed || this.loading || (more && !this.hasMore)) { return; }
    const request: number = ++this.revision;
    const storageRequest: number = more ? this.storageRevision : ++this.storageRevision;
    if (!more) {
      this.storageState = 'loading';
    }
    this.loading = true;
    try {
      const page = await TranscodeFilesModel.listPage(directory, more ? this.offset : 0,
        TranscodeFilesModel.HISTORY_PAGE_SIZE, more ? this.catalog : undefined);
      if (request !== this.revision || this.disposed) { return; }
      this.entries = more ? this.entries.concat(page.entries) : page.entries;
      this.catalog = page.catalog;
      this.offset = page.nextOffset;
      this.hasMore = page.hasMore;
    } finally {
      if (request === this.revision) {
        this.loading = false;
        if (!more) {
          void this.loadStorageUsage(directory, storageRequest);
        }
      }
    }
  }

  private async loadStorageUsage(directory: string, request: number): Promise<void> {
    try {
      const usage: TranscodeStorageSummary = await TranscodeFilesModel.storageUsage(directory);
      if (request === this.storageRevision && !this.disposed) {
        this.storageBytes = usage.bytes;
        this.orphanCount = usage.orphanCount;
        this.storageUpdatedAt = Date.now();
        this.storageState = 'ready';
      }
    } catch (_error) {
      if (request === this.storageRevision && !this.disposed) {
        this.storageState = 'failed';
        Logger.warn('TranscodeHistory', 'Read transcode storage usage failed');
      }
    }
  }

  async refresh(directory: string): Promise<void> {
    this.invalidate();
    await this.load(directory);
  }
}
