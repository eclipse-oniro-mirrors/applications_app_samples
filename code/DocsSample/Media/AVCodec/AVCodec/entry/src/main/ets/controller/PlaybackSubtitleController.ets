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

import { fileIo, picker } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { parseSubtitle, SubtitleTimeline } from '../model/SubtitleModel';
import { TranscodeFileCloser } from './TranscodeFileCloser';
import player from 'libplayer.so';

const MAX_SUBTITLE_BYTES: number = 4 * 1024 * 1024;

// BusinessError的code和message不可枚举，JSON序列化后只剩空对象。
function describeError(error: Object): string {
  const business: BusinessError = error as BusinessError;
  const detail: string | undefined = business.code !== undefined ? business.code + ': ' + business.message :
    (error as Error).message;
  return detail !== undefined ? detail : JSON.stringify(error);
}

// 选择器返回的是文件URI，readText在这类路径上会报文件不存在。按文件描述符读取，与视频源的打开方式一致。
async function readSubtitleFile(file: fileIo.File, isCurrent: () => boolean): Promise<string> {
  const stat: fileIo.Stat = await fileIo.stat(file.fd);
  if (stat.size > MAX_SUBTITLE_BYTES) { throw new Error('Subtitle exceeds 4 MiB'); }
  if (!isCurrent()) { return ''; }
  const bytes: ArrayBuffer = new ArrayBuffer(stat.size);
  await fileIo.read(file.fd, bytes);
  return util.TextDecoder.create('utf-8').decodeWithStream(new Uint8Array(bytes));
}

export class PlaybackSubtitleController {
  private static readonly MAX_CUES: number = 100000;
  private timeline: SubtitleTimeline = new SubtitleTimeline();
  private revision: number = 0;

  async selectAndLoad(isCurrent: () => boolean, onLoaded: (name: string) => void): Promise<string> {
    const request: number = ++this.revision;
    let result: string[] = [];
    try {
      const options = new picker.DocumentSelectOptions();
      options.fileSuffixFilters = ['SRT|.srt', 'WebVTT|.vtt'];
      result = await new picker.DocumentViewPicker().select(options);
    } catch (error) {
      if (request !== this.revision || !isCurrent()) { return ''; }
      throw new Error('Unable to select subtitle: ' + describeError(error));
    }
    if (request !== this.revision || !isCurrent() || result.length === 0) { return ''; }
    return this.load(result[0], isCurrent, onLoaded);
  }

  async load(uri: string, isCurrent: () => boolean = (): boolean => true,
    onLoaded: (name: string) => void = (_name: string): void => {}): Promise<string> {
    const request: number = ++this.revision;
    let content: string = '';
    let file: fileIo.File | undefined = undefined;
    try {
      file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      if (request !== this.revision || !isCurrent()) { return ''; }
      content = await readSubtitleFile(file, (): boolean => request === this.revision && isCurrent());
    } catch (error) {
      if (request !== this.revision || !isCurrent()) { return ''; }
      throw new Error('Unable to read subtitle: ' + describeError(error));
    } finally {
      await TranscodeFileCloser.close(file, 'subtitle.read');
    }
    if (request !== this.revision || !isCurrent()) { return ''; }
    const name: string = uri.substring(uri.lastIndexOf('/') + 1);
    const cues = parseSubtitle(content, name);
    if (cues.length === 0 || cues.length > PlaybackSubtitleController.MAX_CUES) {
      throw new Error('Invalid subtitle cue count: ' + cues.length);
    }
    this.timeline.setCues(cues);
    onLoaded(name);
    return name;
  }

  // 读取容器内的文本字幕轨并按SRT解析；没有字幕轨或转换失败时返回空串。
  async loadEmbedded(path: string, isCurrent: () => boolean, onLoaded: (name: string) => void): Promise<string> {
    const request: number = ++this.revision;
    let file: fileIo.File | undefined = undefined;
    let content: string | undefined = '';
    try {
      file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
      if (request !== this.revision || !isCurrent()) { return ''; }
      const stat: fileIo.Stat = await fileIo.stat(file.fd);
      const pending: Promise<string | undefined> = player.extractEmbeddedSubtitle(file.fd, 0, stat.size);
      content = await pending;
    } catch (error) {
      if (request !== this.revision || !isCurrent()) { return ''; }
      throw new Error('Unable to read embedded subtitle: ' + describeError(error));
    } finally {
      await TranscodeFileCloser.close(file, 'subtitle.track.read');
    }
    if (request !== this.revision || !isCurrent() || content === undefined || content.length === 0) { return ''; }
    const cues = parseSubtitle(content, 'embedded.srt');
    if (cues.length === 0 || cues.length > PlaybackSubtitleController.MAX_CUES) {
      throw new Error('Invalid embedded subtitle cue count: ' + cues.length);
    }
    this.timeline.setCues(cues);
    onLoaded(path.substring(path.lastIndexOf('/') + 1));
    return path;
  }

  textAt(positionUs: number, delayMs: number): string {
    return this.timeline.textAt(positionUs - delayMs * 1000);
  }

  clear(): void { ++this.revision; this.timeline.setCues([]); }
}
