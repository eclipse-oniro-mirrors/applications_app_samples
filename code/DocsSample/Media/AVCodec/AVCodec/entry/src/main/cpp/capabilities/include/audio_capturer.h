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

#ifndef AUDIOCAPTURER_H
#define AUDIOCAPTURER_H

#include <ohaudio/native_audiocapturer.h>
#include <ohaudio/native_audiostreambuilder.h>
#include <ohaudio/native_audiostream_base.h>

#include "sample_info.h"

class AudioCapturer {
public:
    AudioCapturer() = default;
    ~AudioCapturer();

    // 根据录制参数创建采集器，并把采集回调写入audioEncContext的缓存队列。
    // 回调上下文audioEncContext由调用方持有，采集器释放成功前必须保持有效。
    int32_t AudioCapturerInit(const SampleInfo &sampleInfo, CodecUserData *audioEncContext);
    bool AudioCapturerStart();
    // 返回采集器释放结果；失败时保留句柄及构建器。
    int32_t AudioCapturerRelease();

private:
    // 两个句柄遵循“先释放采集器、后销毁构建器”的生命周期顺序。
    OH_AudioCapturer *audioCapturer_ = nullptr;
    OH_AudioStreamBuilder *builder_ = nullptr;
};

#endif
