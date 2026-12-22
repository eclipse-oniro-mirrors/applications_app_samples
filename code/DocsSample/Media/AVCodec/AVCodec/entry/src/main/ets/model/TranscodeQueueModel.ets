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

import { TranscodeAudioMode, TranscodeQualityModel, TranscodeQualitySnapshot } from './TranscodeQualityModel';

export interface TranscodeQueueSettings {
  codecIndex: number;
  modeIndex: number;
  sizeIndex: number;
  bitrateIndex: number;
  encoderCategory: number;
  audioMode: number;
  audioTrack: number;
  resizeMode: number;
}

export interface TranscodeQueueItem {
  id: string; uri: string; title: string; options?: number[]; settings?: TranscodeQueueSettings; grayscale: boolean;
  state: string; progress: number; resultPath: string;
  startTimeMs?: number; endTimeMs?: number;
  rotation?: number; watermarkText?: string;
  quality?: TranscodeQualitySnapshot;
}

@Observed
export class TranscodeQueueModel {
  private static readonly MAX_ITEMS: number = 30;
  public items: TranscodeQueueItem[] = [];
  public paused: boolean = true;
  public stopOnFailure: boolean = false;
  public activeId: string = '';
  private sequence: number = 0;

  static validated(entries: TranscodeQueueItem[]): TranscodeQueueItem[] {
    if (!Array.isArray(entries)) { throw new Error('Invalid transcode queue'); }
    const seen: Set<string> = new Set<string>();
    return entries.map(TranscodeQueueModel.normalize).filter((item: TranscodeQueueItem): boolean => {
      if (item === null || typeof item !== 'object' || typeof item.id !== 'string' ||
        !/^queue_[0-9]+_[0-9]+$/.test(item.id) || seen.has(item.id) ||
        typeof item.uri !== 'string' || item.uri.length === 0 || item.uri.length > 8192 ||
        typeof item.title !== 'string' || item.title.length > 1024 || typeof item.grayscale !== 'boolean' ||
        (item.rotation !== undefined && (!Number.isInteger(item.rotation) || item.rotation < 0 || item.rotation > 3)) ||
        (item.watermarkText !== undefined &&
          (typeof item.watermarkText !== 'string' || item.watermarkText.length > 32)) ||
        typeof item.resultPath !== 'string' || item.resultPath.length > 8192 ||
        !Array.isArray(item.options) || (item.options.length !== 7 && item.options.length !== 8) ||
        !item.options.every((option: number): boolean => Number.isInteger(option) && option >= 0) ||
        item.options[0] > 1 || item.options[1] > 2 || item.options[2] > 3 || item.options[3] > 3 ||
        item.options[4] > 2 || item.options[5] > 2 || item.options[6] > 2147483647 ||
        (item.options.length === 8 && item.options[7] > 2) ||
        (item.options[1] === 2 && (item.quality?.filter ?? 0) > 1) ||
        ((item.rotation ?? 0) !== 0 && item.options[1] !== 2) ||
        ((item.watermarkText ?? '').length > 0 && item.options[1] !== 2) ||
        (item.options[1] === 1 && (item.options[2] !== 0 || item.grayscale || (item.options[7] ?? 0) !== 0 ||
          (item.quality?.filter ?? 0) !== 0)) ||
        !['waiting', 'running', 'completed', 'failed', 'cancelled', 'interrupted', 'publication_pending']
          .includes(item.state) ||
        !Number.isFinite(item.progress) || item.progress < 0 || item.progress > 100 ||
        !TranscodeQueueModel.validRange(item) || !TranscodeQualityModel.valid(item.quality) ||
        (item.quality?.remuxAllAudioTracks === true && item.quality?.operation !== 1) ||
        (item.quality?.remuxAllAudioTracks === true && item.options[5] === TranscodeAudioMode.NONE) ||
        (item.quality?.encodeAllAudioTracks === true && item.options[5] !== TranscodeAudioMode.REENCODE) ||
        (item.quality?.operation === 1 && (item.options[1] !== 0 || item.options[2] !== 0 || item.grayscale ||
          (item.options[7] ?? 0) !== 0 || item.options[5] === 1 || (item.startTimeMs ?? 0) !== 0 ||
          (item.endTimeMs ?? 0) !== 0 || item.quality.filter !== 0 || item.quality.frameRate !== 0))) { return false; }
      seen.add(item.id);
      return true;
    }).slice(0, TranscodeQueueModel.MAX_ITEMS).map((item: TranscodeQueueItem): TranscodeQueueItem => ({
      id: item.id,
      uri: item.uri,
      title: item.title,
      settings: TranscodeQueueModel.settings(item),
      grayscale: item.grayscale,
      state: item.state,
      progress: item.progress,
      resultPath: item.resultPath,
      startTimeMs: item.startTimeMs,
      endTimeMs: item.endTimeMs,
      quality: TranscodeQueueModel.copyQuality(item.quality),
      rotation: item.rotation,
      watermarkText: item.watermarkText
    }));
  }

  static settings(item: TranscodeQueueItem): TranscodeQueueSettings {
    return TranscodeQueueModel.fromLegacy(item.options ?? TranscodeQueueModel.legacy(item.settings));
  }

  private static normalize(item: TranscodeQueueItem): TranscodeQueueItem {
    if (item === null || typeof item !== 'object' || item.options !== undefined) { return item; }
    return {
      id: item.id,
      uri: item.uri,
      title: item.title,
      options: TranscodeQueueModel.legacy(item.settings),
      grayscale: item.grayscale,
      state: item.state,
      progress: item.progress,
      resultPath: item.resultPath,
      startTimeMs: item.startTimeMs,
      endTimeMs: item.endTimeMs,
      quality: item.quality
    };
  }

  private static legacy(settings: TranscodeQueueSettings | undefined): number[] {
    if (settings === undefined || settings === null || typeof settings !== 'object') { return []; }
    return [settings.codecIndex, settings.modeIndex, settings.sizeIndex, settings.bitrateIndex,
      settings.encoderCategory, settings.audioMode, settings.audioTrack, settings.resizeMode];
  }

  private static fromLegacy(options: number[]): TranscodeQueueSettings {
    return {
      codecIndex: options[0],
      modeIndex: options[1],
      sizeIndex: options[2],
      bitrateIndex: options[3],
      encoderCategory: options[4],
      audioMode: options[5],
      audioTrack: options[6],
      resizeMode: options[7] ?? 0
    };
  }

  private static copyQuality(quality: TranscodeQualitySnapshot | undefined): TranscodeQualitySnapshot | undefined {
    if (quality === undefined) { return undefined; }
    return {
      operation: quality.operation,
      filter: quality.filter,
      frameRate: quality.frameRate,
      bitrateMode: quality.bitrateMode,
      keyFrame: quality.keyFrame,
      audioRate: quality.audioRate,
      audioChannels: quality.audioChannels,
      audioBitrate: quality.audioBitrate,
      codecMode: quality.codecMode,
      audioSourceLayout: quality.audioSourceLayout,
      audioResampler: quality.audioResampler,
      deepValidation: quality.deepValidation,
      remuxAllAudioTracks: quality.remuxAllAudioTracks,
      encodeAllAudioTracks: quality.encodeAllAudioTracks,
      audioGainDb: quality.audioGainDb
    };
  }

  private static validRange(item: TranscodeQueueItem): boolean {
    const start: number = item.startTimeMs ?? 0;
    const end: number = item.endTimeMs ?? 0;
    return Number.isInteger(start) && Number.isInteger(end) && start >= 0 && end >= 0 &&
      start <= 2147483647 && end <= 2147483647 && (end === 0 || end > start) &&
      (TranscodeQueueModel.settings(item).modeIndex !== 1 || (start === 0 && end === 0));
  }

  remainingCapacity(): number {
    return Math.max(0, TranscodeQueueModel.MAX_ITEMS - this.items.length);
  }

  add(uri: string, title: string, settings: TranscodeQueueSettings, grayscale: boolean, startTimeMs: number = 0,
    endTimeMs: number = 0, quality?: TranscodeQualitySnapshot, rotation: number = 0,
    watermarkText: string = ''): boolean {
    if (this.remainingCapacity() === 0) { return false; }
    const timestamp: number = Date.now();
    let id: string = this.nextId(timestamp);
    while (this.items.some((item: TranscodeQueueItem): boolean => item.id === id)) {
      id = this.nextId(timestamp);
    }
    this.items = this.items.concat([{
      id: id,
      uri: uri,
      title: title,
      settings: TranscodeQueueModel.fromLegacy(TranscodeQueueModel.legacy(settings)),
      grayscale: grayscale,
      state: 'waiting',
      progress: 0,
      resultPath: '',
      startTimeMs: startTimeMs,
      endTimeMs: endTimeMs,
      rotation: rotation,
      watermarkText: watermarkText,
      quality: TranscodeQueueModel.copyQuality(quality)
    }]);
    return true;
  }
  private nextId(timestamp: number): string {
    this.sequence++;
    return `queue_${timestamp}_${this.sequence}`;
  }

  update(id: string, state: string, progress: number, resultPath: string = ''): void {
    this.items = this.items.map((item: TranscodeQueueItem): TranscodeQueueItem => item.id !== id ? item :
      ({
        id: item.id,
        uri: item.uri,
        title: item.title,
        settings: TranscodeQueueModel.settings(item),
        grayscale: item.grayscale,
        state: state,
        progress: progress,
        resultPath: resultPath,
        startTimeMs: item.startTimeMs,
        endTimeMs: item.endTimeMs,
        quality: item.quality,
        rotation: item.rotation,
        watermarkText: item.watermarkText
      }));
  }
  reassociate(id: string, uri: string, title: string): void {
    if (this.activeId.length > 0 || uri.length === 0) { return; }
    this.items = this.items.map((item: TranscodeQueueItem): TranscodeQueueItem =>
      item.id !== id || item.state === 'publication_pending' ? item : ({
      id: item.id,
      uri: uri,
      title: title,
      settings: TranscodeQueueModel.settings(item),
      grayscale: item.grayscale,
      state: 'waiting', progress: 0, resultPath: '', startTimeMs: item.startTimeMs, endTimeMs: item.endTimeMs,
      quality: item.quality,
      rotation: item.rotation,
      watermarkText: item.watermarkText
    }));
  }
  next(): TranscodeQueueItem | undefined {
    return this.paused ? undefined : this.items.find((item: TranscodeQueueItem): boolean => item.state === 'waiting');
  }
  retry(id: string): void {
    const item: TranscodeQueueItem | undefined = this.items.find((entry: TranscodeQueueItem): boolean =>
      entry.id === id);
    if (item?.state === 'failed' || item?.state === 'cancelled' || item?.state === 'interrupted') {
      this.update(id, 'waiting', 0);
    }
  }
  remove(id: string): void {
    if (id !== this.activeId) { this.items = this.items.filter((item: TranscodeQueueItem): boolean => item.id !== id); }
  }
  move(id: string, direction: number): void {
    const index: number = this.items.findIndex((item: TranscodeQueueItem): boolean => item.id === id);
    if (index < 0 || this.items[index].state !== 'waiting' || (direction !== -1 && direction !== 1)) { return; }
    let target: number = index + direction;
    while (target >= 0 && target < this.items.length && this.items[target].state !== 'waiting') { target += direction; }
    if (target < 0 || target >= this.items.length) { return; }
    const updated: TranscodeQueueItem[] = this.items.slice();
    const item: TranscodeQueueItem = updated[index];
    updated[index] = updated[target];
    updated[target] = item;
    this.items = updated;
  }
  totalProgress(): number {
    return this.items.length === 0 ? 0 : this.items.reduce((sum: number, item: TranscodeQueueItem): number =>
      sum + (item.state === 'completed' ? 100 : item.progress), 0) / this.items.length;
  }
}
