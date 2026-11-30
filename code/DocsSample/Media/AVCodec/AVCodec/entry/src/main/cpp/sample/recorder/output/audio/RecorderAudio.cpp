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

#include "../../core/Recorder.h"

#include <algorithm>

namespace {
constexpr int64_t MICROSECOND = 1000000;
constexpr auto AUDIO_INPUT_ASYNC_WAIT = std::chrono::milliseconds(100);
constexpr auto AUDIO_INPUT_SYNC_WAIT = std::chrono::milliseconds(100);
constexpr int64_t AUDIO_INPUT_QUERY_TIMEOUT_US = 100000;
constexpr int32_t AUDIO_INPUT_CALLBACK_WAIT_MS = 100;
constexpr auto AUDIO_EOS_WAIT = std::chrono::seconds(5);
constexpr int64_t AAC_LC_FRAME_SAMPLES = 1024;
}

int32_t Recorder::CreateAudioEncoder()
{
    int32_t ret = audioEncoder_->Create(sampleInfo_.audio.audioCodecMime);
    CHECK_AND_RETURN_RET_LOG(ret == AVCODEC_SAMPLE_ERR_OK, ret, "Create audio encoder(%{public}s) failed",
                             sampleInfo_.audio.audioCodecMime.c_str());
    AVCODEC_SAMPLE_LOGI("Create audio encoder(%{public}s)", sampleInfo_.audio.audioCodecMime.c_str());

    // Config失败时先销毁codec，再回收临时上下文，避免已注册回调借用悬空指针。
    std::unique_ptr<CodecUserData> context = std::make_unique<CodecUserData>();
    context->recordingAudioStats = &audioStats_;
    context->failureDetails = &failure_;
    ret = audioEncoder_->Config(sampleInfo_, context.get());
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        (void)audioEncoder_->Release();
        return ret;
    }
    audioEncContext_ = std::move(context);

    return AVCODEC_SAMPLE_ERR_OK;
}

// [Start Recorder::AudioEncInputAsyncThread]
void Recorder::AudioEncInputAsyncThread()
{
    while (isStarted_ && !audioInputStopping_) {
        if (audioEncContext_->hasError.load()) {
            AbortRecording("Audio codec callback failed");
            break;
        }
        if (!WaitForAudioInputFrame(AUDIO_INPUT_ASYNC_WAIT)) {
            continue;
        }
        std::unique_lock<std::mutex> inputLock(mediaInputMutex_);
        if (isPaused_ || !isStarted_ || audioInputStopping_) {
            continue;
        }
        const auto bufferInfo = audioEncContext_->inputBufferQueue.Dequeue(AUDIO_INPUT_CALLBACK_WAIT_MS);
        if (audioEncContext_->hasError.load()) {
            AbortRecording("Audio codec callback failed");
            break;
        }
        if (!isStarted_) {
            break;
        }
        if (bufferInfo == nullptr) {
            continue;
        }
        if (!SubmitAudioInputFrame(*bufferInfo, sampleInfo_.audio.audioMaxInputSize)) {
            break;
        }
    }
}
// [End Recorder::AudioEncInputAsyncThread]

bool Recorder::WaitForAudioInputFrame(std::chrono::milliseconds timeout)
{
    std::unique_lock<std::mutex> lock(audioEncContext_->inputMutex);
    audioEncContext_->inputCond.wait_for(lock, timeout, [this]() {
        return !isStarted_ || audioInputStopping_ || audioEncContext_->hasError ||
            (!isPaused_ && audioEncContext_->CaptureSize() >= sampleInfo_.audio.audioMaxInputSize);
    });
    return isStarted_ && !audioInputStopping_ && !audioEncContext_->hasError && !isPaused_ &&
        audioEncContext_->CaptureSize() >= sampleInfo_.audio.audioMaxInputSize;
}

bool Recorder::SubmitAudioInputFrame(CodecBufferInfo &bufferInfo, int32_t capturedBytes, int32_t paddingBytes)
{
    // buffer地址仅在填充并提交给编码器期间有效，不跨回调或工作线程保存。
    OH_AVBuffer *buffer = bufferInfo.buffer;
    const int32_t inputSize = capturedBytes + paddingBytes;
    const int32_t capacity = buffer == nullptr ? -1 : OH_AVBuffer_GetCapacity(buffer);
    uint8_t *inputBufferAddr = buffer == nullptr ? nullptr : OH_AVBuffer_GetAddr(buffer);
    if (inputSize <= 0 || inputBufferAddr == nullptr || capacity < inputSize) {
        AbortRecording("Invalid audio input buffer");
        return false;
    }

    bool readSuccess = true;
    if (capturedBytes > 0) {
        std::unique_lock<std::mutex> lock(audioEncContext_->inputMutex);
        readSuccess = audioEncContext_->ReadCache(inputBufferAddr, capturedBytes);
        audioStats_.Capture(0, audioEncContext_->CaptureSize());
    }
    if (!readSuccess) {
        AbortRecording("Audio cache read failed");
        return false;
    }

    std::fill_n(inputBufferAddr + capturedBytes, paddingBytes, 0);
    bufferInfo.attr.size = inputSize;
    bufferInfo.attr.offset = 0;
    // PCM没有容器时间戳，按已提交的S16LE样本帧生成微秒PTS，避免重复使用零时间戳。
    bufferInfo.attr.pts = audioCaptureOffsetUs_ +
        audioSubmittedFrames_ * MICROSECOND / sampleInfo_.audio.audioSampleRate;
    bufferInfo.attr.flags = isAudioEncFirstFrame_ ? AVCODEC_BUFFER_FLAGS_CODEC_DATA : AVCODEC_BUFFER_FLAGS_NONE;
    isAudioEncFirstFrame_ = false;
    const int32_t ret = audioEncoder_->PushInputBuffer(bufferInfo);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        AbortRecording("Audio input push failed");
        return false;
    }
    ++audioEncContext_->inputFrameCount;
    audioSubmittedFrames_ += inputSize / sampleInfo_.audio.audioChannelCount / sizeof(int16_t);
    return true;
}

// [Start Recorder::AudioEncOutputAsyncThread]
void Recorder::AudioEncOutputAsyncThread()
{
    while (isStarted_) {
        const auto bufferInfo = audioEncContext_->outputBufferQueue.Dequeue();
        if (!isStarted_ || audioEncContext_->hasError.load()) {
            if (bufferInfo != nullptr && audioEncoder_->FreeOutputBuffer(*bufferInfo) != AVCODEC_SAMPLE_ERR_OK) {
                failure_.Record("recorder.audio.release", AVCODEC_SAMPLE_ERR_ERROR,
                    "Return audio output while stopping failed");
            }
            if (isStarted_) {
                AbortRecording("Audio codec callback failed");
            }
            break;
        }
        if (bufferInfo == nullptr) {
            continue;
        }
        if (!ProcessAudioOutputBuffer(*bufferInfo)) {
            break;
        }
    }
    FinishAudioOutputThread();
}
// [End Recorder::AudioEncOutputAsyncThread]

// [Start Recorder::AudioEncInputSyncThread]
void Recorder::AudioEncInputSyncThread()
{
    while (isStarted_ && !audioInputStopping_) {
        if (audioEncContext_->hasError.load()) {
            AbortRecording("Audio codec callback failed");
            break;
        }
        if (!WaitForAudioInputFrame(AUDIO_INPUT_SYNC_WAIT)) {
            continue;
        }
        // PCM充足后才取得输入Buffer，同步模式只通过Query/Get获取。
        std::unique_lock<std::mutex> inputLock(mediaInputMutex_);
        if (isPaused_ || !isStarted_ || audioInputStopping_) {
            continue;
        }
        CodecBufferInfo bufferInfo;
        const int32_t ret = audioEncoder_->GetInputBuffer(bufferInfo, AUDIO_INPUT_QUERY_TIMEOUT_US);
        if (!isStarted_) {
            break;
        }
        if (ret == AVCODEC_SAMPLE_ERR_AGAIN) {
            continue;
        }
        if (ret != AVCODEC_SAMPLE_ERR_OK) {
            AbortRecording("Synchronous audio input buffer retrieval failed");
            break;
        }
        if (!SubmitAudioInputFrame(bufferInfo, sampleInfo_.audio.audioMaxInputSize)) {
            break;
        }
    }
}
// [End Recorder::AudioEncInputSyncThread]

// [Start Recorder::AudioEncOutputSyncThread]
void Recorder::AudioEncOutputSyncThread()
{
    while (isStarted_) {
        if (audioEncContext_->hasError.load()) {
            AbortRecording("Audio codec callback failed");
            break;
        }
        CodecBufferInfo bufferInfo;
        const int32_t ret = audioEncoder_->GetOutputBuffer(bufferInfo, codecBufferTimeoutUs);
        if (!isStarted_) {
            if (ret == AVCODEC_SAMPLE_ERR_OK &&
                audioEncoder_->FreeOutputBuffer(bufferInfo) != AVCODEC_SAMPLE_ERR_OK) {
                failure_.Record("recorder.audio.release", AVCODEC_SAMPLE_ERR_ERROR,
                    "Return audio output while stopping failed");
            }
            break;
        }
        if (ret == AVCODEC_SAMPLE_ERR_AGAIN) {
            continue;
        }
        if (ret != AVCODEC_SAMPLE_ERR_OK) {
            AbortRecording("Audio output buffer retrieval failed");
            break;
        }
        if (!ProcessAudioOutputBuffer(bufferInfo)) {
            break;
        }
    }
    FinishAudioOutputThread();
}
// [End Recorder::AudioEncOutputSyncThread]

// 同步和异步模式共用写入路径，保证两种模式对buffer归还和错误处理的规则一致。
bool Recorder::ProcessAudioOutputBuffer(CodecBufferInfo &bufferInfo)
{
    ++audioEncContext_->outputFrameCount;
    const bool eos = (bufferInfo.attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;
    // EOS可携带最后一个音频样本。只清除写入Muxer的标记，保留归还Buffer时的原始属性。
    OH_AVCodecBufferAttr sampleAttr = bufferInfo.attr;
    sampleAttr.flags &= ~static_cast<uint32_t>(AVCODEC_BUFFER_FLAGS_EOS);
    const bool media = sampleAttr.size > 0 && (sampleAttr.flags & AVCODEC_BUFFER_FLAGS_CODEC_DATA) == 0;
    if (media) {
        if (audioStats_.Output(bufferInfo.attr.pts, bufferInfo.attr.size)) {
            sessionReport_.Event("audio.first_output");
        }
    }
    int32_t writeRet = AVCODEC_SAMPLE_ERR_OK;
    if (sampleAttr.size > 0) {
        const int64_t begin = RecorderClockUs();
        writeRet = muxer_->WriteSample(muxer_->GetAudioTrackId(), bufferInfo.buffer, sampleAttr);
        audioStats_.Write(true, RecorderClockUs() - begin, writeRet == AVCODEC_SAMPLE_ERR_OK);
        if (writeRet == AVCODEC_SAMPLE_ERR_OK && secondaryMuxer_ != nullptr) {
            const int64_t secondaryBegin = RecorderClockUs();
            writeRet = secondaryMuxer_->WriteSample(
                secondaryMuxer_->GetAudioTrackId(), bufferInfo.buffer, sampleAttr);
            audioStats_.Write(false, RecorderClockUs() - secondaryBegin, writeRet == AVCODEC_SAMPLE_ERR_OK);
        }
    }
    // 即使写入失败也先归还同一索引，随后由正常的错误收尾路径释放会话。
    const int32_t freeRet = audioEncoder_->FreeOutputBuffer(bufferInfo);
    if (writeRet != AVCODEC_SAMPLE_ERR_OK || freeRet != AVCODEC_SAMPLE_ERR_OK) {
        AbortRecording(writeRet != AVCODEC_SAMPLE_ERR_OK ? "Write encoded audio sample failed" :
            "Release encoded audio buffer failed");
        return false;
    }
    if (eos) {
        audioOutputEosReceived_ = true;
        sessionReport_.Event("audio.eos");
        audioStats_.Stop();
        outputDoneCond_.notify_all();
        return false;
    }
    return true;
}

void Recorder::FinishAudioOutputThread()
{
    audioStats_.Stop();
    sessionReport_.Event("audio.thread_end");
    AVCODEC_SAMPLE_LOGI("Audio output finished, output frames: %{public}u", audioEncContext_->outputFrameCount.load());
    std::lock_guard<std::mutex> lock(outputDoneMutex_);
    audioOutputDone_.store(true);
    outputDoneCond_.notify_all();
}

int32_t Recorder::FinishAudioInput()
{
    const auto deadline = std::chrono::steady_clock::now() + AUDIO_EOS_WAIT;
    const auto &audio = sampleInfo_.audio;
    if (audio.audioChannelCount <= 0 || audio.audioMaxInputSize <= 0 || audio.audioSampleRate <= 0) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    const int64_t frameBytes = static_cast<int64_t>(audio.audioChannelCount) * sizeof(int16_t);
    const int64_t maxFramesPerBuffer = audio.audioMaxInputSize / frameBytes;
    if (maxFramesPerBuffer == 0) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    int64_t capturedFrames = 0;
    {
        std::lock_guard<std::mutex> lock(audioEncContext_->inputMutex);
        capturedFrames = static_cast<int64_t>(audioEncContext_->CaptureSize() / static_cast<size_t>(frameBytes));
    }
    // AAC-LC编码器可缓存不足1024个采样帧的PCM。将尾段补齐后再提交空EOS，防止编码器丢弃缓存。
    const int64_t remainder = (audioSubmittedFrames_ + capturedFrames) % AAC_LC_FRAME_SAMPLES;
    int64_t paddingFrames = audio.audioCodecMime == OH_AVCODEC_MIMETYPE_AUDIO_AAC && remainder != 0 ?
        AAC_LC_FRAME_SAMPLES - remainder : 0;
    while (isStarted_ && !audioEncContext_->hasError.load()) {
        CodecBufferInfo bufferInfo;
        const int32_t result = GetDrainAudioInput(bufferInfo, deadline);
        if (result != AVCODEC_SAMPLE_ERR_OK) {
            return result;
        }
        const int64_t frames = std::min(capturedFrames + paddingFrames, maxFramesPerBuffer);
        if (frames == 0) {
            return audioEncoder_->NotifyEndOfStream(bufferInfo);
        }
        const int64_t framesFromCapture = std::min(capturedFrames, frames);
        const int64_t framesFromPadding = frames - framesFromCapture;
        if (!SubmitAudioInputFrame(bufferInfo, static_cast<int32_t>(framesFromCapture * frameBytes),
            static_cast<int32_t>(framesFromPadding * frameBytes))) {
            return AVCODEC_SAMPLE_ERR_ERROR;
        }
        capturedFrames -= framesFromCapture;
        paddingFrames -= framesFromPadding;
    }
    return AVCODEC_SAMPLE_ERR_ERROR;
}

// 取待排空的PCM或EOS输入Buffer时，两个模式共用同一个截止时间。
// [Start recorder_audio_eos_sync]
int32_t Recorder::GetDrainAudioInput(CodecBufferInfo &bufferInfo, std::chrono::steady_clock::time_point deadline)
{
    while (isStarted_ && !audioEncContext_->hasError.load()) {
        const auto remaining = deadline - std::chrono::steady_clock::now();
        if (remaining <= std::chrono::steady_clock::duration::zero()) {
            break;
        }
        if (!sampleInfo_.codec.codecSyncMode) {
            const auto remainingMs = std::chrono::ceil<std::chrono::milliseconds>(remaining).count();
            return GetDrainAudioInputAsync(bufferInfo, static_cast<int32_t>(remainingMs));
        }
        const int64_t remainingUs = std::chrono::ceil<std::chrono::microseconds>(remaining).count();
        const int32_t result = audioEncoder_->GetInputBuffer(bufferInfo,
            std::min(remainingUs, AUDIO_INPUT_QUERY_TIMEOUT_US));
        if (result != AVCODEC_SAMPLE_ERR_AGAIN) {
            return isStarted_ && !audioEncContext_->hasError.load() ? result : AVCODEC_SAMPLE_ERR_ERROR;
        }
    }
    return AVCODEC_SAMPLE_ERR_ERROR;
}
// [End recorder_audio_eos_sync]

// [Start recorder_audio_eos_async]
int32_t Recorder::GetDrainAudioInputAsync(CodecBufferInfo &bufferInfo, int32_t remainingMs)
{
    const auto input = audioEncContext_->inputBufferQueue.Dequeue(remainingMs);
    if (input == nullptr || !isStarted_ || audioEncContext_->hasError.load()) {
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    bufferInfo = *input;
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End recorder_audio_eos_async]
