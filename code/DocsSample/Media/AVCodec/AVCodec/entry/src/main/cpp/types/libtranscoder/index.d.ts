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

/** 文字水印位图，宽高以像素计。 */
export interface TranscodeWatermark {
  width: number;
  height: number;
  rgba: ArrayBuffer;
}

export interface TranscodeRequest {
  inputFd: number;
  outputFd: number;
  mime: string;
  bitrate: number;
  longEdge: number;
  useSurfaceInput: boolean;
  gpuProcessing?: boolean;
  grayscale: boolean;
  /** 顺时针旋转的四分之一圈数，0到3。仅OpenGL处理路径可用。 */
  rotation?: number;
  /** 页面绘制的文字位图，Native只使用透明度通道。 */
  watermark?: TranscodeWatermark;
  resizeMode?: number;
  encoderCategory: number;
  audioMode: number;
  audioTrack: number;
  startTimeMs?: number;
  endTimeMs?: number;
  remuxOnly?: boolean;
  /** Video decoder/encoder: 0 synchronous (default), 1 callbacks. Preview stays synchronous; remux ignores it. */
  codecMode?: number;
  scalingFilter?: number;
  frameRateLimit?: number;
  bitrateMode?: number;
  keyFrameIntervalMs?: number;
  audioSampleRate?: number;
  audioChannels?: number;
  /** Source order declaration for six-channel AAC conversion: 0 unspecified, 1 5.1 side, 2 5.1 back. */
  audioSourceLayout?: number;
  audioBitrate?: number;
  audioResampler?: number;
  previewTimeMs?: number;
  deepValidation?: boolean;
  remuxAllAudioTracks?: boolean;
  /** AAC重编码时把全部音轨各编码为一条MP4音轨。 */
  encodeAllAudioTracks?: boolean;
  /** AAC编码前的音频增益，单位dB，范围[-24,24]。 */
  audioGainDb?: number;
}

export interface TranscodeMeasurement {
  name: string;
  calls: number;
  totalMs: number;
  averageMs: number;
  p95Ms: number;
  maxMs: number;
}

export interface TranscodeStatus {
  cleanupStage?: string;
  recoverableOutput?: boolean;
  cleanupUnconfirmed?: boolean;
  cleanupCode?: number;
  state: number;
  stage: string;
  detail: string;
  errorCode: number;
  progress: number;
  frames: number;
  bytes: number;
  outputWidth: number;
  outputHeight: number;
  audioCopied: boolean;
  elapsedMs: number;
  firstFrameMs: number;
  fps: number;
  speed: number;
  remainingSeconds: number;
  decoderWaitMs: number;
  encoderInputWaitMs: number;
  encoderOutputWaitMs: number;
  copiedBytes: number;
  fileBytes: number;
  availableBytes: number;
  estimatedBytes: number;
  diagnostics: TranscodeMeasurement[];
  decoderName: string;
  encoderName: string;
  sourceWidth: number;
  sourceHeight: number;
  durationUs: number;
  sourceFrameRate: number;
  sourceMime: string;
  audioTracks: string[];
  audioTrackIds: number[];
  selectedAudioChannels: number;
  subtitleTracks?: string[];
  minBitrate: number;
  maxBitrate: number;
  audioBytes: number;
  audioMode: number;
  outputDurationUs?: number;
  outputValidation?: string;
  sampleValidation?: string;
  expectedDurationUs?: number;
  validationNotes?: string[];
  samplePoints?: string[];
  previewWidth?: number;
  previewHeight?: number;
  previewRgba?: ArrayBuffer;
  originalWidth?: number;
  originalHeight?: number;
  originalRgba?: ArrayBuffer;
  previewTimeMs?: number;
  droppedFrames?: number;
}

export const start: (options: TranscodeRequest) => Promise<TranscodeStatus>;
export const inspect: (options: TranscodeRequest) => Promise<TranscodeStatus>;
export const preview: (options: TranscodeRequest) => Promise<TranscodeStatus>;
export const getStatus: () => TranscodeStatus;
export const cancel: () => boolean;

export interface MediaInspectionResult {
  text: string;
  code: number;
  cleanupUnconfirmed: boolean;
  limited: boolean;
}

export const inspectCompressedSamples: (fd: number, track: number, startUs: number,
  endUs: number) => Promise<MediaInspectionResult>;
export const inspectRecordingFrames: (fd: number) => Promise<MediaInspectionResult>;
