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

#ifndef WIKI_RECORDER_FRAME_RECEIVER_H
#define WIKI_RECORDER_FRAME_RECEIVER_H

#include <condition_variable>
#include <mutex>
#include <multimedia/image_framework/image/image_native.h>
#include <multimedia/image_framework/image/image_receiver_native.h>
#include <multimedia/player_framework/native_avbuffer.h>

namespace VideoRecorder {
class FrameReceiver {
public:
    ~FrameReceiver();
    uint64_t Open(int32_t width, int32_t height);
    void Wake();
    OH_ImageNative *ReadLatest();
    bool Copy(OH_ImageNative *image, OH_AVBuffer *buffer, int32_t stride, int32_t sliceHeight) const;

private:
    static void OnImage(OH_ImageReceiverNative *receiver, void *userData);
    OH_ImageReceiverNative *receiver_ = nullptr;
    std::mutex mutex_;
    std::condition_variable ready_;
    bool available_ = false;
    bool registered_ = false;
    int32_t width_ = 0;
    int32_t height_ = 0;
};
} // namespace VideoRecorder
#endif
