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

export enum PlayerState {
  IDLE = 0,
  INITIALIZING = 1,
  READY = 2,
  PLAYING = 3,
  STOPPING = 4,
  SEEKING = 5,
  PAUSED = 6,
  CLEANUP_PENDING = 7,
}

export type PlaybackCompletionReason = 'completed' | 'stopped' | 'error'

export interface PlayOptions {
  videoCodecName?: string;
  /** Dump文件大小上限（MiB）；0表示不限。 */
  dumpMaxMiB?: number;
  /** Dump写入时长上限（秒）；0表示不限。 */
  dumpMaxSeconds?: number;
  /** 网络或本地URI输入（可选）；提供时优先于fd，需申请ohos.permission.INTERNET权限。 */
  inputUri?: string;
  /** 沙箱文件路径输入（可选），走自定义数据源；提供时优先于fd。 */
  inputFilePath?: string;
  inputFileFd: number;
  inputFileOffset: number;
  inputFileSize: number;
  videoDecoderType: number;
  videoDecoderRunMode: number;
  videoDecoderSyncMode: number;
  isSmartFluencySupported: boolean;
  enableVideoDump: boolean;
  retainLastFrame?: boolean;
  enableLowLatency?: boolean;
  outputInDecodingOrder?: boolean;
  convertHdrVividToBt709?: boolean;
  /** 播放音量，取值范围为 [0, 1]。 */
  audioVolume?: number;
  /** 创建播放任务的音频渲染器时生效。 */
  enableAudioLowLatency?: boolean;
  /** 容器中的音轨索引；-1表示选择第一条音轨。 */
  audioTrackIndex?: number;
}

export interface PlaybackResult {
  success: boolean;
  reason: PlaybackCompletionReason;
  rendererReleasePending?: boolean;
}

export const play: (
  options: PlayOptions,
  cbFn: (result: PlaybackResult) => void
) => boolean

export interface PlaybackStartResult {
  started: boolean;
  /** 为true时，输入资源须保留至完成回调。 */
  completionOwned: boolean;
}

/** 工作线程初始化和启动；完成通知仍在资源释放后到达。 */
export const playAsync: (options: PlayOptions, cbFn: (result: PlaybackResult) => void) => Promise<PlaybackStartResult>

export const playNative: (
  inputFileFd: number,
  inputFileOffset: number,
  inputFileSize: number,
  videoDecoderType: number,
  videoDecoderRunMode: number,
  videoDecoderSyncMode: number,
  isSmartFluencySupported: boolean,
  enableVideoDump: boolean,
  cbFn: (success: boolean) => void
) => boolean

export const stop: () => boolean

export const pause: () => boolean

export const resume: () => boolean

export const seekTo: (positionUs: number) => boolean

/** 在工作线程重建编解码器；同一时刻只接受一个异步跳转请求。
 * 可继续查询状态和进度，其他控制操作应在跳转完成后执行。
 */
export const seekToAsync: (positionUs: number) => Promise<boolean>

export const selectAudioTrack: (trackIndex: number) => boolean

export const selectAudioTrackAsync: (trackIndex: number) => Promise<boolean>

export const getState: () => PlayerState

export interface PlaybackTimelineEvent {
  sequence: number;
  seekId: number;
  elapsedUs: number;
  mediaUs: number;
  stage: string;
}

export interface PlaybackDiagnostics {
  sessionId: string;
  requestedConfiguration: string;
  observedConfiguration: string;
  events: PlaybackTimelineEvent[];
  presentCallP95Us: number;
  presentCallMaxUs: number;
  presentCallSamples: number;
  syncAvailable: boolean;
  avOffsetUs: number;
  averageAbsoluteOffsetUs: number;
  maxAbsoluteOffsetUs: number;
  audioDevicePendingUs: number;
  audioQueueDurationUs: number;
  audioUnderruns: number;
  syncDrops: number;
  /** 跳转重建成功且目标帧可输出前为 -1。 */
  seekRebuildUs: number;
  seekFirstOutputUs: number;
  audioInterrupted: boolean;
  audioInterruptions: number;
  lastAudioInterruptHint: number;
  backgroundPaused: boolean;
}

export interface NativeCleanupFailure {
  stage: string;
  code: number;
  message: string;
}

export interface PlaybackFailure {
  stage: string;
  code: number;
  message: string;
  mime: string;
  codecName: string;
  runMode: number;
}

export interface VideoCapabilityRequest {
  codecName: string;
  mimeType: string;
  codecType: number;
  width: number;
  height: number;
  frameRate: number;
}

export interface VideoCapabilityCheck {
  supported: boolean;
  sizeSupported: boolean;
  frameRateRangeAvailable: boolean;
  frameRateRange: DeviceCodecCapabilityRange;
  reason: string;
}

export const checkVideoCapability: (request: VideoCapabilityRequest) => VideoCapabilityCheck

export interface PlaybackInfo {
  cleanupProgress?: { stage: string; elapsedMs: number; totalMs: number; revision: number; active: boolean; };
  failure: PlaybackFailure;
  cleanupFailure?: NativeCleanupFailure;
  state: PlayerState;
  speed: number;
  durationUs: number;
  positionUs: number;
  hasVideo: boolean;
  hasAudio: boolean;
  isSmartFluencyAvailable: boolean;
  isHdrVividConfirmed: boolean;
  isSoftwareDecoderFallbackUsed: boolean;
  isBufferMode: boolean;
  videoOutputFrames: number;
  videoRenderedFrames: number;
  videoDroppedFrames: number;
  audioOutputBuffers: number;
  bufferPresentFrames: number;
  bufferPresentFailures: number;
  bufferPresentAverageUs: number;
  videoSinkDiagnostics: VideoSinkDiagnostics;
  diagnostics: PlaybackDiagnostics;
}

export interface VideoSinkDiagnostics {
  available: boolean;
  frames: number;
  failures: number;
  cacheHits: number;
  cacheMisses: number;
  averageFrameUs: number;
  averageNativeImageWaitUs: number;
  averageNativeImageAcquireUs: number;
  averageAcquireFenceWaitUs: number;
  averageImportUs: number;
  averageGpuWaitUs: number;
  averageCommandRecordUs: number;
  averageSubmitUs: number;
}

export const getPlaybackInfo: () => PlaybackInfo
export const getCompletedPlaybackInfo: () => PlaybackInfo

export interface VideoMediaInfo {
  codecMime: string;
  width: number;
  height: number;
  frameRate: number;
  bitrate: number;
  profile: number;
  rotation: number;
  isHdrVividContainerSignaled: boolean;
  isHdrVividConfirmed: boolean;
}

export interface AudioMediaInfo {
  codecMime: string;
  sampleFormat: number;
  sampleRate: number;
  channelCount: number;
  channelLayout: number;
  bitrate: number;
  aacAdts: number;
  codecConfigLength: number;
}

export interface DecoderInfo {
  type: number;
  runMode: number;
  syncMode: number;
  videoDumpEnabled: boolean;
  softwareDecoderFallbackUsed: boolean;
}

export interface MediaTrackInfo {
  index: number;
  type: number;
  codecMime: string;
  audioSampleRate: number;
  audioChannelCount: number;
  bitrate: number;
  formatDump: string;
}

export interface MediaInfo {
  available: boolean;
  elementaryStream: boolean;
  fileSize: number;
  durationUs: number;
  trackCount: number;
  sourceFormatDump: string;
  video: VideoMediaInfo;
  audio: AudioMediaInfo;
  decoder: DecoderInfo;
  tracks: MediaTrackInfo[];
}

export const getMediaInfo: () => MediaInfo

export interface NativeSeekPreview {
  width: number;
  height: number;
  rgba: ArrayBuffer;
}

/** 从当前本地裸码流的只读索引预览最近的同步帧，时间单位为微秒。 */
export const fetchSeekPreview: (fd: number, offset: number, length: number, timeUs: number,
  width: number, height: number) => Promise<NativeSeekPreview | undefined>

/** 读取容器内首条纯文本字幕轨并转换为SRT；没有可转换的字幕轨时返回undefined。 */
export const extractEmbeddedSubtitle: (fd: number, offset: number, length: number) => Promise<string | undefined>

/** 解码器回收演练：逐个启动硬件H.264解码器并保持holdSeconds秒，统计被系统回收的实例数。 */
export interface DecoderReclaimDrillResult {
  started: number;
  reclaimed: number;
  /** 0表示全部启动成功，1创建失败，2配置失败，3启动失败。 */
  failedStage: number;
  failedCode: number;
  /** 实例创建完毕后保持的秒数。 */
  holdSeconds: number;
  durationMs: number;
}

/** holdSeconds为10到600的整数；超出范围时Promise被拒绝。 */
export const runDecoderReclaimDrill: (holdSeconds: number) => Promise<DecoderReclaimDrillResult>

/** 演练进度：ready为1表示实例已创建完毕，可以退到后台。 */
export interface DecoderReclaimDrillProgress {
  started: number;
  ready: number;
  reclaimed: number;
}

export const getReclaimDrillProgress: () => DecoderReclaimDrillProgress | undefined

/** 解码输出帧的RGBA数据，宽高为零表示当前送显模式没有可读像素。 */
export interface NativeFrameCapture {
  width: number;
  height: number;
  rgba: ArrayBuffer;
}

/** 请求视频输出线程保存下一帧，随后通过getFrameCapture取走结果。 */
export const requestFrameCapture: () => void

/** 取走已保存的帧；尚未收到帧时返回undefined。 */
export const getFrameCapture: () => NativeFrameCapture | undefined

/** 返回系统公布的编解码能力；该查询不会创建编解码器实例。 */
export interface DeviceCodecCapabilityRange {
  min: number;
  max: number;
}

export interface DeviceCodecProfileLevels {
  profile: number;
  levels: number[];
}

export interface DeviceCodecCapability {
  codecType: number;
  codecName: string;
  mimeType: string;
  hardware: boolean;
  maxInstances: number;
  videoWidthRange?: DeviceCodecCapabilityRange;
  videoHeightRange?: DeviceCodecCapabilityRange;
  videoFrameRateRange?: DeviceCodecCapabilityRange;
  videoWidthAlignment?: number;
  videoHeightAlignment?: number;
  videoPixelFormats: number[];
  profiles: number[];
  profileLevels: DeviceCodecProfileLevels[];
  audioSampleRates: number[];
  audioSampleRateRanges: DeviceCodecCapabilityRange[];
  audioChannelCountRange?: DeviceCodecCapabilityRange;
  encoderBitrateRange?: DeviceCodecCapabilityRange;
}

export const getDeviceCodecCapabilities: () => DeviceCodecCapability[]

export const isSmartFluencyAvailable: () => boolean

export const setPlaybackSpeed: (
  speed: number,
) => void

export const setVolume: (
  volume: number,
) => void

export const setTransform: (
  transformHint: number,
) => void

export const setSmartFluencyEnabled: (
  enabled: boolean,
) => void

export const onThermalWarningReceived: (
  ratio: number,
) => void

export const onThermalLevelRecovered: () => void

/** 设置应用进入后台后是否继续播放。 */
export const setBackgroundPlaybackEnabled: (enabled: boolean) => void

/** 通知Native播放器Ability前后台状态变化。 */
export const setAppBackground: (background: boolean) => void
