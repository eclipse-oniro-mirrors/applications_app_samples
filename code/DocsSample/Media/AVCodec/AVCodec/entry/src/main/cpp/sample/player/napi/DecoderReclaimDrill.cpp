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

#include "NativePlayerContext.h"

#include <chrono>
#include <new>
#include <memory>
#include <thread>
#include <vector>
#include "sample_info.h"
#include "video_decoder.h"
#include <multimedia/player_framework/native_avcodec_base.h>
#include "av_codec_sample_error.h"

namespace {
constexpr int32_t MAX_DRILL_SESSIONS = 64;
constexpr int32_t DRILL_WIDTH = 1280;
constexpr int32_t DRILL_HEIGHT = 720;
constexpr double DRILL_FRAME_RATE = 30.0;
constexpr int32_t SETTLE_WAIT_MS = 200;
constexpr int32_t RESULT_WAIT_MS = 2000;
constexpr int32_t STAGE_CREATED = 1;
constexpr int32_t STAGE_CONFIGURED = 2;
constexpr int32_t STAGE_STARTED = 3;

struct ReclaimDrillResult {
    int32_t started = 0;
    int32_t reclaimed = 0;
    // 0表示全部会话启动成功；否则记录首个失败的阶段和错误码。
    int32_t failedStage = 0;
    int32_t failedCode = 0;
    int64_t durationMs = 0;
};

struct DrillWork {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    ReclaimDrillResult result;
};

// 上下文先于解码器构造、晚于解码器销毁，回收回调期间始终有效。
struct DrillSession {
    SampleInfo info;
    CodecUserData context;
    VideoDecoder decoder;
};

int32_t StartDrillSession(DrillSession &session, int32_t &code)
{
    session.info.video.videoCodecMime = OH_AVCODEC_MIMETYPE_VIDEO_AVC;
    session.info.video.videoWidth = DRILL_WIDTH;
    session.info.video.videoHeight = DRILL_HEIGHT;
    session.info.video.frameRate = DRILL_FRAME_RATE;
    session.info.video.pixelFormat = AV_PIXEL_FORMAT_NV12;
    int32_t ret = session.decoder.Create(OH_AVCODEC_MIMETYPE_VIDEO_AVC, VIDEO_HW_DECODER);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        code = ret;
        return STAGE_CREATED;
    }
    ret = session.decoder.Config(session.info, &session.context);
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        code = ret;
        return STAGE_CONFIGURED;
    }
    ret = session.decoder.Start();
    if (ret != AVCODEC_SAMPLE_ERR_OK) {
        code = ret;
        return STAGE_STARTED;
    }
    return 0;
}

// 逐个启动硬件解码器并等待回收回调；不送入码流，用来观察系统在实例压力下的回收行为。
void RunDrill(ReclaimDrillResult &result)
{
    const auto startedAt = std::chrono::steady_clock::now();
    std::vector<std::unique_ptr<DrillSession>> sessions;
    for (int32_t index = 0; index < MAX_DRILL_SESSIONS; ++index) {
        auto session = std::make_unique<DrillSession>();
        result.failedStage = StartDrillSession(*session, result.failedCode);
        if (result.failedStage != 0) { break; }
        ++result.started;
        sessions.push_back(std::move(session));
        std::this_thread::sleep_for(std::chrono::milliseconds(SETTLE_WAIT_MS));
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(RESULT_WAIT_MS));
    for (const auto &session : sessions) {
        if (session->context.isReclaimed.load()) { ++result.reclaimed; }
    }
    result.durationMs = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::steady_clock::now() - startedAt).count();
}

void ExecuteDrill(napi_env, void *data)
{
    try {
        RunDrill(static_cast<DrillWork *>(data)->result);
    } catch (const std::bad_alloc &) {
        auto &result = static_cast<DrillWork *>(data)->result;
        result.failedStage = STAGE_CREATED;
        result.failedCode = AVCODEC_SAMPLE_ERR_ERROR;
    }
}

bool SetDrillNumber(napi_env env, napi_value object, const char *key, int64_t number)
{
    napi_value value = nullptr;
    return napi_create_int64(env, number, &value) == napi_ok &&
        napi_set_named_property(env, object, key, value) == napi_ok;
}

void CompleteDrill(napi_env env, napi_status status, void *data)
{
    const std::unique_ptr<DrillWork> work(static_cast<DrillWork *>(data));
    napi_value result = nullptr;
    if (status == napi_ok && napi_create_object(env, &result) == napi_ok &&
        SetDrillNumber(env, result, "started", work->result.started) &&
        SetDrillNumber(env, result, "reclaimed", work->result.reclaimed) &&
        SetDrillNumber(env, result, "failedStage", work->result.failedStage) &&
        SetDrillNumber(env, result, "failedCode", work->result.failedCode) &&
        SetDrillNumber(env, result, "durationMs", work->result.durationMs)) {
        (void)napi_resolve_deferred(env, work->deferred, result);
    } else {
        napi_value failure = nullptr;
        (void)napi_get_undefined(env, &failure);
        (void)napi_reject_deferred(env, work->deferred, failure);
    }
    (void)napi_delete_async_work(env, work->work);
}
} // namespace

napi_value RunDecoderReclaimDrill(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value promise = nullptr;
    napi_deferred deferred = nullptr;
    if (napi_create_promise(env, &deferred, &promise) != napi_ok) { return nullptr; }
    auto work = std::make_unique<DrillWork>();
    work->deferred = deferred;
    napi_value name = nullptr;
    if (napi_create_string_utf8(env, "DecoderReclaimDrill", NAPI_AUTO_LENGTH, &name) != napi_ok ||
        napi_create_async_work(env, nullptr, name, ExecuteDrill, CompleteDrill, work.get(), &work->work) != napi_ok ||
        napi_queue_async_work(env, work->work) != napi_ok) {
        napi_value failure = nullptr;
        (void)napi_get_undefined(env, &failure);
        (void)napi_reject_deferred(env, deferred, failure);
        return promise;
    }
    (void)work.release();
    return promise;
}
