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

#include <cinttypes>
#include <optional>
#include <shared_mutex>
#include <utility>
#include "AudioOutputPump.h"
#include "av_codec_sample_log.h"
#include "dfx/error/av_codec_sample_error.h"

#undef LOG_TAG
#define LOG_TAG "AudioOutputPump"

namespace {
constexpr int64_t CODEC_BUFFER_TIMEOUT_US = 100000;
}

AudioOutputPump::AudioOutputPump(Config config)
    : decoder_(config.decoder), context_(config.context), running_(config.running),
      playbackFailed_(config.playbackFailed),
      outputPrepareCallback_(std::move(config.outputPrepareCallback)),
      outputCallback_(std::move(config.outputCallback)),
      dumpCallback_(std::move(config.dumpCallback))
{
}

void AudioOutputPump::MarkPlaybackFailed(const char *message)
{
    AVCODEC_SAMPLE_LOGE("%{public}s", message);
    playbackFailed_ = true;
    running_ = false;
}

bool AudioOutputPump::ReleaseOutputBuffer(const CodecBufferInfo &bufferInfo, const char *reason)
{
    if (bufferInfo.buffer == nullptr) {
        return true;
    }
    // 输出Buffer一旦交给解码器复用，不能再读取buffer指针或属性。
    const int32_t ret = decoder_.FreeOutputBuffer(bufferInfo);
    if (ret == AVCODEC_SAMPLE_ERR_OK) {
        return true;
    }
    AVCODEC_SAMPLE_LOGE("Free audio output buffer failed, reason: %{public}s, index: %{public}u, ret: %{public}d",
        reason, bufferInfo.bufferIndex, ret);
    MarkPlaybackFailed("Free audio output buffer failed");
    return false;
}

bool AudioOutputPump::EnqueueOutput(CodecBufferInfo &bufferInfo)
{
    if (bufferInfo.buffer == nullptr) {
        MarkPlaybackFailed("Audio output buffer is null");
        return false;
    }
    uint8_t *source = OH_AVBuffer_GetAddr(bufferInfo.buffer);
    if (source == nullptr) {
        MarkPlaybackFailed("Audio output buffer address is null");
        return false;
    }
    if (bufferInfo.attr.offset < 0 || bufferInfo.attr.size <= 0) {
        MarkPlaybackFailed("Audio output buffer range is invalid");
        return false;
    }
    const int32_t capacity = OH_AVBuffer_GetCapacity(bufferInfo.buffer);
    if (capacity < 0 || bufferInfo.attr.offset > capacity ||
        bufferInfo.attr.size > capacity - bufferInfo.attr.offset) {
        MarkPlaybackFailed("Audio output buffer exceeds its capacity");
        return false;
    }
    source += bufferInfo.attr.offset;

    // renderQueue由解码输出线程写入、音频渲染回调读取；复制期间加锁，防止读取半个PCM Buffer。
    std::unique_lock<std::mutex> lock(context_.outputMutex);
    if (!context_.renderQueue.Write(source, static_cast<size_t>(bufferInfo.attr.size))) {
        MarkPlaybackFailed("PCM queue rejected the audio buffer");
        return false;
    }
    context_.endPosAudioBufferPts = bufferInfo.attr.pts;
    context_.UpdateAudioQueueDuration();
    return true;
}

bool AudioOutputPump::QueueOutputBuffer(CodecBufferInfo &bufferInfo, bool dumpOutput)
{
    context_.outputFrameCount++;
    if (outputPrepareCallback_ && !outputPrepareCallback_(bufferInfo)) {
        return false;
    }
    if (!outputCallback_) {
        MarkPlaybackFailed("Audio output callback is empty");
        return false;
    }
    if (!running_ || !EnqueueOutput(bufferInfo)) {
        return false;
    }
    if (dumpOutput && dumpCallback_) {
        dumpCallback_(bufferInfo);
    }
    return true;
}

bool AudioOutputPump::HandleOutputBuffer(CodecBufferInfo &bufferInfo, bool dumpOutput)
{
    const bool queued = QueueOutputBuffer(bufferInfo, dumpOutput);
    const int32_t size = bufferInfo.attr.size;
    const int64_t pts = bufferInfo.attr.pts;
    if (!ReleaseOutputBuffer(bufferInfo, "audio output")) {
        return false;
    }
    if (queued) {
        outputCallback_(size, pts);
    }
    return running_ && !playbackFailed_;
}

// [Start AudioOutputPump::ProcessAsyncOutput]
bool AudioOutputPump::ProcessAsyncOutput()
{
    CHECK_AND_RETURN_RET_LOG(running_, false, "Audio decoder output thread out");
    std::shared_ptr<CodecBufferInfo> bufferInfo = context_.outputBufferQueue.Dequeue();
    std::shared_lock<std::shared_mutex> codecLock(context_.codecMutex);
    if (bufferInfo == nullptr) {
        AVCODEC_SAMPLE_LOGW("Buffer queue is empty, continue");
        return true;
    }
    if (!running_) {
        (void)ReleaseOutputBuffer(*bufferInfo, "audio output worker stopped");
        return false;
    }
    if (bufferInfo->attr.flags & AVCODEC_BUFFER_FLAGS_EOS) {
        if (bufferInfo->attr.size > 0) {
            (void)HandleOutputBuffer(*bufferInfo, true);
        } else {
            (void)ReleaseOutputBuffer(*bufferInfo, "audio output EOS");
        }
        AVCODEC_SAMPLE_LOGI("Catch EOS, audio output thread out");
        return false;
    }
    return HandleOutputBuffer(*bufferInfo, true);
}
// [End AudioOutputPump::ProcessAsyncOutput]

// [Start AudioOutputPump::ProcessSyncOutput]
bool AudioOutputPump::ProcessSyncOutput()
{
    CHECK_AND_RETURN_RET_LOG(running_, false, "Audio decoder output sync thread out");
    CodecBufferInfo bufferInfo;
    std::optional<OH_AVCodecBufferAttr> queuedTail;
    const int32_t ret = decoder_.GetOutputBuffer(bufferInfo, CODEC_BUFFER_TIMEOUT_US,
        [this, &queuedTail](const CodecBufferInfo &eosOutput) {
            // 同步EOS在解码器内归还，只能在这次回调里复制尾帧。
            if (!running_) {
                return;
            }
            CodecBufferInfo output = eosOutput;
            if (QueueOutputBuffer(output, false)) {
                queuedTail = output.attr;
            }
        });
    if (ret != AVCODEC_SAMPLE_ERR_OK && ret != AVCODEC_SAMPLE_ERR_AGAIN && ret != AVCODEC_SAMPLE_ERR_END) {
        MarkPlaybackFailed("Audio decoder output failed");
        return false;
    }
    if (ret == AVCODEC_SAMPLE_ERR_END) {
        if (queuedTail.has_value()) {
            outputCallback_(queuedTail->size, queuedTail->pts);
        }
        AVCODEC_SAMPLE_LOGI("Catch EOS, audio output thread out");
        return false;
    }
    if (!running_) {
        if (ret == AVCODEC_SAMPLE_ERR_OK) {
            (void)ReleaseOutputBuffer(bufferInfo, "audio output worker stopped");
        }
        return false;
    }
    if (ret == AVCODEC_SAMPLE_ERR_AGAIN) {
        return true;
    }
    return HandleOutputBuffer(bufferInfo, false);
}
// [End AudioOutputPump::ProcessSyncOutput]
