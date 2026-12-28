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

export const playNative: (
  inputFileFd: number,
  inputFileOffset: number,
  inputFileSize: number,
  cbFn: () => void,
  audioCbFn: () => void
) => void;

export const stopNative: () => void

export const releaseNative: () => void

export const resetNative: () => void

export const pauseNative: () => void

export const resumeNative: () => void

export const speedNative: (
  speed: number
) => void

export const setSurfaceNative: (
  surfaceId: string
) => void

export const seekNative: (
  seekTime: number,
  mode: number,
  acc: boolean,
) => void

export const setVolumeNative: (
  volume: number,
) => void

export const getDurationTime: (
) => number

export const getProgressTime: (
) => number

export const startNative: () => void

export const prepareNative: () => number

export const startDecoderNative: () => void

export const renderFirstFrameNative: () => void

export const startRenderNative: () => void

export const startAudioNative: () => void




