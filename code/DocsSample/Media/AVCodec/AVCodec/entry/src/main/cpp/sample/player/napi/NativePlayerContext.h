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

#ifndef AVCODEC_SAMPLE_NATIVE_PLAYER_CONTEXT_H
#define AVCODEC_SAMPLE_NATIVE_PLAYER_CONTEXT_H

#include <atomic>
#include <memory>
#include <mutex>
#include "Player.h"
#include "napi/native_api.h"

struct NativePlayerSession {
    Player player;
    // NAPI的JS线程与跳转工作线程共享该标记。重建codec期间，
    // 它阻止其他控制操作继续访问Player。
    std::atomic<bool> seeking { false };
    enum class Operation { NONE, START, SEEK, TRACK };
    bool Begin(Operation operation)
    {
        std::lock_guard<std::mutex> lock(commandMutex);
        if (currentOperation != Operation::NONE) {
            return false;
        }
        stopPending = false;
        currentOperation = operation;
        seeking = true;
        return true;
    }
    bool StopPending()
    {
        std::lock_guard<std::mutex> lock(commandMutex);
        return stopPending;
    }
    bool RequestStop()
    {
        std::lock_guard<std::mutex> lock(commandMutex);
        if (currentOperation == Operation::NONE) {
            return player.Stop() == 0;
        }
        stopPending = true;
        return true;
    }
    void Finish()
    {
        std::lock_guard<std::mutex> lock(commandMutex);
        if (stopPending) {
            (void)player.Stop();
        }
        currentOperation = Operation::NONE;
        seeking = false;
    }
    bool TryBeginSeekPreview()
    {
        return !seekPreviewPending.exchange(true);
    }

    void FinishSeekPreview()
    {
        seekPreviewPending.store(false);
    }

private:
    std::mutex commandMutex;
    Operation currentOperation = Operation::NONE;
    bool stopPending = false;
    // 缩略图使用独立解码器。预览请求之间互斥，与播放器控制命令分开。
    std::atomic<bool> seekPreviewPending { false };
};

struct NativePlayerContext {
    std::shared_ptr<NativePlayerSession> session = std::make_shared<NativePlayerSession>();
};

inline std::shared_ptr<NativePlayerSession> GetNativePlayerSession(napi_env env)
{
    void *data = nullptr;
    if (napi_get_instance_data(env, &data) != napi_ok || data == nullptr) {
        return nullptr;
    }
    return static_cast<NativePlayerContext *>(data)->session;
}

napi_value SeekToAsync(napi_env env, napi_callback_info info);
napi_value SelectAudioTrackAsync(napi_env env, napi_callback_info info);
// 在工作线程上用独立解码器生成缩略图，完成后释放本次请求的文件描述符。
napi_value FetchSeekPreview(napi_env env, napi_callback_info info);
// 在工作线程上读取容器内的文本字幕轨并转换为SRT，完成后释放本次请求的文件描述符。
napi_value ExtractEmbeddedSubtitle(napi_env env, napi_callback_info info);
// 在工作线程上逐个启动硬件解码器并统计被系统回收的实例数。
napi_value RunDecoderReclaimDrill(napi_env env, napi_callback_info info);
// 返回当前演练已启动的实例数、是否就绪和已被回收的实例数。
napi_value GetReclaimDrillProgress(napi_env env, napi_callback_info info);
int32_t StartPlayerPlayback(NativePlayerSession &session, SampleInfo &info,
    PlaybackCompletionCallback callback, void *data);

#endif // AVCODEC_SAMPLE_NATIVE_PLAYER_CONTEXT_H
