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

import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { TranscodeStatus, TranscodeMeasurement } from 'libtranscoder.so';
import { LocalizedText } from '../common/LocalizedText';
import { MediaDocumentExport } from '../controller/MediaDocumentExport';
import { MediaSourceCleanup, MediaSourceResources } from '../controller/MediaSourceCleanup';
import { TranscodeFileCloser } from '../controller/TranscodeFileCloser';
import { MediaFileActivity } from './MediaFileActivity';
import { MediaPartialCleanup, MediaRecoveryFiles } from './MediaRecoveryFiles';
import { MediaFileWriter } from './MediaFileWriter';
import { idleTranscodeStatus } from './TranscodeStatusModel';

const reportTimestamp: Date = new Date(0);
const MAX_HISTORY_BYTES: number = 262144;
const RECOVERY_METADATA_TIMEOUT_MS: number = 3000;
const FILE_NOT_FOUND: number = 13900002;

export interface TranscodeHistoryEntry {
  id: string;
  createdAt: number;
  title: string;
  configuration: string;
  status: TranscodeStatus;
  hasFile: boolean;
  recovered?: boolean;
  reportUnavailable?: boolean;
  queueItemId?: string;
  publicationPending?: boolean;
  publicationErrorCode?: number;
}

export interface TranscodeHistoryCleanup {
  closePending: boolean;
}

export interface TranscodeStorageSummary {
  bytes: number;
  fileCount: number;
  orphanCount: number;
}

export interface TranscodeHistoryPage {
  entries: TranscodeHistoryEntry[];
  nextOffset: number;
  hasMore: boolean;
  catalog: TranscodeHistorySource[];
}

export interface TranscodeHistorySource {
  id: string;
  hasReport: boolean;
  hasMedia: boolean;
  hasPendingMedia?: boolean;
}

export interface TranscodeHistoryFiles {
  entry: TranscodeHistoryEntry | undefined;
  hasOutput: boolean;
}

interface TranscodeReportRead {
  state: 'missing' | 'unreadable' | 'invalid' | 'ready';
  entry?: TranscodeHistoryEntry;
}

export class TranscodeFilesModel {
  public static readonly HISTORY_PAGE_SIZE: number = 100;
  private static readonly deferredPublications: Set<string> = new Set<string>();

  static deferPublicationUntilRestart(output: string): void {
    TranscodeFilesModel.deferredPublications.add(output);
  }

  static publicationRequiresRestart(output: string): boolean {
    return TranscodeFilesModel.deferredPublications.has(output);
  }

  static async publicationFilesMissing(directory: string, id: string): Promise<boolean> {
    if (!TranscodeFilesModel.validId(id)) { throw new Error('Invalid transcode id'); }
    const parent: fileIo.Stat | undefined = await TranscodeFilesModel.statIfPresent(directory);
    if (parent === undefined) { return true; }
    if (!parent.isDirectory() || parent.isSymbolicLink()) { throw new Error('Unsafe output directory'); }
    const output: string = `${directory}/${id}.mp4`;
    return await TranscodeFilesModel.statIfPresent(output) === undefined &&
      await TranscodeFilesModel.statIfPresent(`${output}.pending`) === undefined;
  }

  static async isPublishedVideoAvailable(directory: string, id: string): Promise<boolean> {
    if (!TranscodeFilesModel.validId(id)) { return false; }
    const parent: fileIo.Stat | undefined = await TranscodeFilesModel.statIfPresent(directory);
    if (parent === undefined || !parent.isDirectory() || parent.isSymbolicLink()) { return false; }
    const output: fileIo.Stat | undefined = await TranscodeFilesModel.statIfPresent(`${directory}/${id}.mp4`);
    return output !== undefined && output.isFile() && !output.isSymbolicLink() && output.size > 0;
  }

  private static async statIfPresent(path: string): Promise<fileIo.Stat | undefined> {
    try {
      return await fileIo.lstat(path);
    } catch (error) {
      if ((error as BusinessError).code === FILE_NOT_FOUND) { return undefined; }
      throw error as Error;
    }
  }

  static validId(id: string): boolean { return /^transcoded_[0-9]+$/.test(id); }

  static report(entry: TranscodeHistoryEntry): string {
    const status: TranscodeStatus = entry.status;
    reportTimestamp.setTime(entry.createdAt);
    const lines: string[] = ['AVCodec Transcode · ' + entry.id, reportTimestamp.toISOString(),
      entry.configuration, 'state=' + status.state + ' stage=' + status.stage + ' error=' + status.errorCode,
      status.stage === 'files' ? 'Local file operation failed (private path omitted).' : status.detail,
      'decoder=' + status.decoderName, 'encoder=' + status.encoderName,
      status.sourceMime + ' ' + status.sourceWidth + 'x' + status.sourceHeight +
      ' -> ' + status.outputWidth + 'x' + status.outputHeight,
      'elapsed=' + status.elapsedMs.toFixed(1) + 'ms firstFrame=' + status.firstFrameMs.toFixed(1) +
      'ms fps=' + status.fps.toFixed(2) + ' speed=' + status.speed.toFixed(2) + 'x',
      'frames=' + status.frames + ' dropped=' + (status.droppedFrames ?? 0) +
      ' videoBytes=' + status.bytes + ' audioBytes=' + status.audioBytes +
      ' fileBytes=' + status.fileBytes + ' copiedBytes=' + status.copiedBytes,
      'outputValidation=' + (status.outputValidation || 'not recorded') +
      ' sampleValidation=' + (status.sampleValidation || 'not recorded') +
      ' outputDurationUs=' + (status.outputDurationUs ?? 0) + ' expectedDurationUs=' + (status.expectedDurationUs ?? 0),
      'waitMs: decoder=' + status.decoderWaitMs.toFixed(1) + ' encoderInput=' +
      status.encoderInputWaitMs.toFixed(1) + ' encoderOutput=' + status.encoderOutputWaitMs.toFixed(1),
      'API wall time; not hardware execution latency. P95 covers the most recent 256 calls.'];
    if (entry.publicationPending === true) {
      lines.push(`publication=pending error=${entry.publicationErrorCode ?? 'unknown'}`);
    }
    if (status.cleanupStage !== undefined && status.cleanupStage.length > 0) {
      lines.push(`cleanup=${status.cleanupStage} error=${status.cleanupCode ?? 'unknown'}`);
    }
    (status.samplePoints ?? []).forEach((point: string): void => { lines.push(`sample: ${point}`); });
    (status.validationNotes ?? []).forEach((note: string): void => { lines.push('validation: ' + note); });
    status.diagnostics.forEach((metric: TranscodeMeasurement): void => {
      lines.push(metric.name + ': calls=' + metric.calls + ' avg=' + metric.averageMs.toFixed(3) +
        'ms p95=' + metric.p95Ms.toFixed(3) + 'ms max=' + metric.maxMs.toFixed(3) + 'ms');
    });
    return lines.join(String.fromCharCode(10));
  }

  // 报告关闭确认后再发布。写入或同步失败时保留原异常。
  static async persist(directory: string, entry: TranscodeHistoryEntry,
    cleanup?: TranscodeHistoryCleanup): Promise<void> {
    if (!TranscodeFilesModel.validId(entry.id)) {
      throw new Error('Invalid transcode id');
    }
    const path: string = `${directory}/${entry.id}.json`;
    const pending: string = `${path}.pending`;
    const file: fileIo.File = await fileIo.open(pending, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY |
      fileIo.OpenMode.TRUNC | fileIo.OpenMode.NOFOLLOW);
    let closed: boolean = true;
    try {
      await MediaFileWriter.writeAll(file.fd, JSON.stringify(entry));
      await fileIo.fsync(file.fd);
    } finally {
      closed = await TranscodeFileCloser.close(file);
      if (cleanup !== undefined) {
        cleanup.closePending = !closed;
      }
    }
    if (!closed) {
      throw new Error('Transcode history file close unconfirmed');
    }
    await fileIo.rename(pending, path);
  }

  static async list(directory: string): Promise<TranscodeHistoryEntry[]> {
    return (await TranscodeFilesModel.listPage(directory, 0, TranscodeFilesModel.HISTORY_PAGE_SIZE)).entries;
  }

  private static async scanHistory(directory: string): Promise<TranscodeHistorySource[]> {
    const sources: Map<string, TranscodeHistorySource> = new Map<string, TranscodeHistorySource>();
    for (const name of await fileIo.listFile(directory)) {
      if (!/^transcoded_[0-9]+[.](json|mp4([.]pending)?)$/.test(name)) { continue; }
      const id: string = name.substring(0, name.indexOf('.'));
      const source: TranscodeHistorySource = sources.get(id) ?? { id: id, hasReport: false, hasMedia: false };
      if (name.endsWith('.json')) {
        source.hasReport = true;
      } else if (name.endsWith('.mp4')) {
        source.hasMedia = true;
      } else {
        source.hasPendingMedia = true;
      }
      sources.set(id, source);
    }
    return Array.from(sources.values()).sort((a: TranscodeHistorySource, b: TranscodeHistorySource): number =>
      Number(b.id.split('_')[1]) - Number(a.id.split('_')[1]) || a.id.localeCompare(b.id));
  }

  static async listPage(directory: string, offset: number, pageSize: number,
    catalog?: TranscodeHistorySource[]): Promise<TranscodeHistoryPage> {
    if (!Number.isInteger(offset) || offset < 0 || !Number.isInteger(pageSize) || pageSize < 1) {
      throw new Error('Invalid history page');
    }
    if (!await fileIo.access(directory)) { return { entries: [], nextOffset: 0, hasMore: false, catalog: [] }; }
    const directoryStat: fileIo.Stat = await fileIo.lstat(directory);
    if (!directoryStat.isDirectory() || directoryStat.isSymbolicLink()) { throw new Error('Unsafe history directory'); }
    const sources: TranscodeHistorySource[] = catalog ?? await TranscodeFilesModel.scanHistory(directory);
    const entries: TranscodeHistoryEntry[] = [];
    const end: number = Math.min(sources.length, offset + Math.min(pageSize, TranscodeFilesModel.HISTORY_PAGE_SIZE));
    for (const source of sources.slice(offset, end)) {
      const entry: TranscodeHistoryEntry | undefined = await TranscodeFilesModel.loadHistoryEntry(directory, source);
      if (entry !== undefined) {
        entries.push(entry);
      }
    }
    return { entries: entries, nextOffset: end, hasMore: end < sources.length, catalog: sources };
  }

  // 删除中途失败时，从磁盘重新读取该条记录和视频的状态。
  static async readEntryFiles(directory: string, id: string): Promise<TranscodeHistoryFiles> {
    if (!TranscodeFilesModel.validId(id)) {
      throw new Error('Invalid transcode id');
    }
    if (!await fileIo.access(directory)) {
      return { entry: undefined, hasOutput: false };
    }
    const directoryStat: fileIo.Stat = await fileIo.lstat(directory);
    if (!directoryStat.isDirectory() || directoryStat.isSymbolicLink()) {
      throw new Error('Unsafe output directory');
    }
    const entry: TranscodeHistoryEntry | undefined = await TranscodeFilesModel.loadHistoryEntry(directory,
      { id: id, hasReport: true, hasMedia: true, hasPendingMedia: true });
    return { entry: entry, hasOutput: await TranscodeFilesModel.statOutput(directory, id) !== undefined };
  }

  private static async loadHistoryEntry(directory: string,
    source: TranscodeHistorySource): Promise<TranscodeHistoryEntry | undefined> {
    const id: string = source.id;
    const output: fileIo.Stat | undefined = source.hasMedia ? await TranscodeFilesModel.statOutput(directory, id) :
      undefined;
    const pending: fileIo.Stat | undefined = source.hasPendingMedia ?
      await TranscodeFilesModel.statOutput(directory, id, true) : undefined;
    let read: TranscodeReportRead = await TranscodeFilesModel.readHistory(directory, id);
    if (read.state === 'missing' && (pending !== undefined || output !== undefined)) {
      read = await TranscodeFilesModel.readHistory(directory, id, true);
    }
    const report: TranscodeHistoryEntry | undefined = read.entry;
    if (report !== undefined) {
      const canPublish: boolean = report.status.state === 2 || TranscodeFilesModel.needsPublicationValidation(report);
      report.hasFile = output !== undefined && canPublish;
      report.publicationPending = output === undefined && pending !== undefined && canPublish;
      return report;
    }
    if (read.state !== 'missing') {
      if (output === undefined && pending === undefined) {
        return undefined;
      }
      const unavailable: TranscodeHistoryEntry =
        TranscodeFilesModel.recoveredEntry(id, (output ?? pending)?.size ?? 0);
      unavailable.recovered = output !== undefined;
      unavailable.reportUnavailable = true;
      return unavailable;
    }
    if (output !== undefined) {
      return TranscodeFilesModel.recoveredEntry(id, output.size);
    }
    return pending === undefined ? undefined : TranscodeFilesModel.recoveredEntry(id, pending.size, true);
  }

  private static needsPublicationValidation(entry: TranscodeHistoryEntry): boolean {
    const status: TranscodeStatus = entry.status;
    // 兼容旧报告中已校验、随后因ArkTS文件关闭失败而标为失败的成品。
    return status.recoverableOutput === true || (status.state === 4 && status.stage === 'complete' &&
      status.cleanupStage === 'files.close' &&
      (entry.publicationPending === true || status.outputValidation === 'passed' ||
      status.outputValidation === 'warning'));
  }

  private static async readHistory(directory: string, id: string,
    pending: boolean = false): Promise<TranscodeReportRead> {
    const path: string = `${directory}/${id}.json${pending ? '.pending' : ''}`;
    let content: string;
    try {
      const stat: fileIo.Stat | undefined = await TranscodeFilesModel.statIfPresent(path);
      if (stat === undefined) {
        return { state: 'missing' };
      }
      if (!stat.isFile() || stat.isSymbolicLink() || stat.size > MAX_HISTORY_BYTES) {
        return { state: 'invalid' };
      }
      content = await fileIo.readText(path, { length: MAX_HISTORY_BYTES });
    } catch (_error) {
      return { state: 'unreadable' };
    }
    try {
      const entry: TranscodeHistoryEntry = JSON.parse(content) as TranscodeHistoryEntry;
      if (entry === null || entry.id !== id || !Number.isFinite(entry.createdAt) || typeof entry.title !== 'string' ||
        (entry.queueItemId !== undefined && (typeof entry.queueItemId !== 'string' ||
          !/^queue_[0-9]+_[0-9]+$/.test(entry.queueItemId))) ||
        typeof entry.configuration !== 'string' || entry.status === null || !Array.isArray(entry.status.diagnostics) ||
        !Number.isInteger(entry.status.state) || entry.status.state < 2 || entry.status.state > 4) {
        return { state: 'invalid' };
      }
      TranscodeFilesModel.report(entry);
      entry.recovered = false;
      entry.reportUnavailable = false;
      return { state: 'ready', entry: entry };
    } catch (_error) {
      return { state: 'invalid' };
    }
  }

  private static async statOutput(directory: string, id: string,
    pending: boolean = false): Promise<fileIo.Stat | undefined> {
    try {
      const stat: fileIo.Stat = await fileIo.lstat(`${directory}/${id}.mp4${pending ? '.pending' : ''}`);
      return stat.isFile() && !stat.isSymbolicLink() && stat.size > 0 ? stat : undefined;
    } catch (_error) { return undefined; }
  }

  private static recoveredEntry(id: string, bytes: number, pending: boolean = false): TranscodeHistoryEntry {
    const status: TranscodeStatus = idleTranscodeStatus();
    status.fileBytes = bytes;
    return {
      id: id,
      createdAt: Number(id.substring('transcoded_'.length)),
      title: id + '.mp4',
      configuration: '',
      status: status,
      hasFile: false,
      recovered: true,
      publicationPending: pending
    };
  }

  static async verifyRecoveredOutput(directory: string, id: string, pending: boolean = false): Promise<boolean> {
    if (!TranscodeFilesModel.validId(id) || MediaFileActivity.isCleanupUnconfirmed()) { return false; }
    const directoryStat: fileIo.Stat = await fileIo.lstat(directory);
    if (!directoryStat.isDirectory() || directoryStat.isSymbolicLink()) { return false; }
    const candidate: fileIo.Stat | undefined = await TranscodeFilesModel.statOutput(directory, id, pending);
    if (candidate === undefined || MediaFileActivity.isCleanupUnconfirmed()) {
      return false;
    }
    const path: string = `${directory}/${id}.mp4${pending ? '.pending' : ''}`;
    const file: fileIo.File = await fileIo.open(path, fileIo.OpenMode.READ_ONLY | fileIo.OpenMode.NOFOLLOW);
    const resources: MediaSourceResources = { file: file };
    let verified: boolean = false;
    let closed: boolean = true;
    try {
      const stat: fileIo.Stat = await fileIo.stat(file.fd);
      if (stat.isFile() && stat.size > 0) {
        const extractor: media.AVMetadataExtractor = await media.createAVMetadataExtractor();
        resources.reader = extractor;
        extractor.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
        const metadata: media.AVMetadata | undefined =
          await extractor.fetchMetadataWithTimeout(RECOVERY_METADATA_TIMEOUT_MS);
        if (metadata !== undefined) {
          const width: number = Number(metadata.videoWidth);
          const height: number = Number(metadata.videoHeight);
          const duration: number = Number(metadata.duration);
          verified = Number.isFinite(width) && width > 0 && Number.isFinite(height) && height > 0 &&
            (!pending || (Number.isFinite(duration) && duration > 0));
        }
      }
    } finally {
      closed = await MediaSourceCleanup.close(resources, 'transcode.recovery') === 'released';
    }
    return verified && closed && !MediaFileActivity.isCleanupUnconfirmed();
  }

  static async clear(directory: string): Promise<void> {
    if (!await fileIo.access(directory)) { return; }
    const directoryStat: fileIo.Stat = await fileIo.lstat(directory);
    if (!directoryStat.isDirectory() || directoryStat.isSymbolicLink()) { throw new Error('Unsafe cleanup directory'); }
    for (const name of await fileIo.listFile(directory)) {
      if (!/^transcoded_[0-9]+[.](mp4([.]part)?|json([.]pending)?)$/.test(name)) { continue; }
      const path: string = directory + '/' + name;
      const stat: fileIo.Stat = await fileIo.lstat(path);
      if (stat.isFile() && !stat.isSymbolicLink()) { await fileIo.unlink(path); }
    }
  }

  static async storageUsage(directory: string): Promise<TranscodeStorageSummary> {
    const summary: TranscodeStorageSummary = { bytes: 0, fileCount: 0, orphanCount: 0 };
    if (!await fileIo.access(directory)) { return summary; }
    const directoryStat: fileIo.Stat = await fileIo.lstat(directory);
    if (!directoryStat.isDirectory() || directoryStat.isSymbolicLink()) { throw new Error('Unsafe output directory'); }
    const names: Set<string> = new Set<string>(await fileIo.listFile(directory));
    for (const name of names) {
      if (!/^transcoded_[0-9]+[.](mp4([.](part|pending))?|json([.]pending)?)$/.test(name)) { continue; }
      const stat: fileIo.Stat = await fileIo.lstat(directory + '/' + name);
      if (!stat.isFile() || stat.isSymbolicLink()) { continue; }
      summary.bytes += stat.size;
      summary.fileCount++;
      if (MediaRecoveryFiles.isOrphan(name, names, true)) { summary.orphanCount++; }
    }
    return summary;
  }

  // 记下已确认不存在的文件，便于删除中途失败时更新状态。
  static async deleteEntry(directory: string, id: string, absentPaths?: Set<string>): Promise<void> {
    if (!TranscodeFilesModel.validId(id)) { throw new Error('Invalid transcode id'); }
    if (TranscodeFilesModel.publicationRequiresRestart(`${directory}/${id}.mp4`)) {
      throw new Error('Restart required before removing the transcode output');
    }
    if (!await fileIo.access(directory)) { return; }
    const directoryStat: fileIo.Stat = await fileIo.lstat(directory);
    if (!directoryStat.isDirectory() || directoryStat.isSymbolicLink()) { throw new Error('Unsafe output directory'); }
    const paths: string[] = [];
    // 先删除视频。删除失败时保留报告，避免失败任务被当作缺少报告的暂存成品。
    for (const suffix of ['.mp4', '.mp4.part', '.mp4.pending', '.json.pending', '.json']) {
      const path: string = directory + '/' + id + suffix;
      if (!await fileIo.access(path)) {
        absentPaths?.add(path);
        continue;
      }
      const stat: fileIo.Stat = await fileIo.lstat(path);
      if (stat.isSymbolicLink() || !stat.isFile()) { throw new Error('Unsafe transcode file'); }
      paths.push(path);
    }
    for (const path of paths) {
      await fileIo.unlink(path);
      absentPaths?.add(path);
    }
  }

  static async cleanupOrphans(directory: string): Promise<MediaPartialCleanup> {
    return await MediaRecoveryFiles.removeOrphans(directory, true);
  }

  static async retryPublication(directory: string, id: string, queueItemId?: string): Promise<string> {
    const output: string = `${directory}/${id}.mp4`;
    if (TranscodeFilesModel.publicationRequiresRestart(output)) {
      throw new Error('Restart required before publishing the transcode output');
    }
    const files: TranscodeHistoryFiles = await TranscodeFilesModel.readEntryFiles(directory, id);
    if (queueItemId !== undefined && files.entry?.queueItemId !== queueItemId) {
      throw new Error('Transcode output belongs to a different queue item');
    }
    if (!MediaFileActivity.isCleanupUnconfirmed() && files.hasOutput && files.entry?.reportUnavailable !== true &&
      (files.entry?.hasFile === true || files.entry?.recovered === true)) {
      return output;
    }
    if (files.entry?.publicationPending !== true || MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error('No pending transcode publication');
    }
    const needsVerification: boolean = files.entry.recovered === true ||
      TranscodeFilesModel.needsPublicationValidation(files.entry);
    if (needsVerification && !await TranscodeFilesModel.verifyRecoveredOutput(directory, id, true)) {
      throw new Error('Unverified transcode output');
    }
    if (await fileIo.access(output) || MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error('Cannot publish the pending transcode output');
    }
    await fileIo.rename(`${output}.pending`, output);
    return output;
  }

  static async export(context: common.Context, entry: TranscodeHistoryEntry): Promise<boolean> {
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error(LocalizedText.get($r('app.string.transcode_close_unconfirmed')));
    }
    const paths: string[] = await new picker.DocumentViewPicker(context).save({ newFileNames: [entry.id + '.txt'] });
    if (paths.length === 0) { return false; }
    if (MediaFileActivity.isCleanupUnconfirmed()) {
      throw new Error(LocalizedText.get($r('app.string.transcode_close_unconfirmed')));
    }
    const closed: boolean = await MediaDocumentExport.writeText(paths[0], TranscodeFilesModel.report(entry));
    if (!closed) {
      throw new Error(LocalizedText.get($r('app.string.transcode_close_unconfirmed')));
    }
    return true;
  }
}
