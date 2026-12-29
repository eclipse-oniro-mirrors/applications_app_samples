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

#include "PlayerNative.h"
#include <memory>
#include <uv.h>
#include "Player.h"
#include "PlayerNapiParser.h"
#include "PlayerNapiSerializer.h"
#include "NativePlayerContext.h"
#include "av_codec_sample_log.h"
#include "dfx/error/av_codec_sample_error.h"
#include "plugin_manager.h"

#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0xFF00
#define LOG_TAG "player"

namespace {
void DestroyNativePlayerContext(napi_env env, void *data, void *hint)
{
    (void)env;
    (void)hint;
    delete static_cast<NativePlayerContext *>(data);
}

Player *GetPlayer(napi_env env, bool allowSeeking = false)
{
    const auto session = GetNativePlayerSession(env);
    if (session == nullptr || (session->seeking.load() && !allowSeeking)) {
        return nullptr;
    }
    return &session->player;
}

struct CallbackContext {
    napi_env env = nullptr;
    napi_ref callbackRef = nullptr;
    bool structuredResult = false;
    PlaybackCompletion completion;
};

struct AsyncStartWork {
    std::shared_ptr<NativePlayerSession> session;
    SampleInfo info;
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    CallbackContext *callback = nullptr;
    bool started = false;
};

void DestroyCallbackContext(CallbackContext *context)
{
    if (context == nullptr) {
        return;
    }
    if (context->env != nullptr && context->callbackRef != nullptr) {
        napi_delete_reference(context->env, context->callbackRef);
        context->callbackRef = nullptr;
    }
    delete context;
}

void InvokeJsCallback(CallbackContext &context)
{
    napi_handle_scope scope = nullptr;
    if (napi_open_handle_scope(context.env, &scope) != napi_ok) {
        return;
    }

    napi_value callback = nullptr;
    const bool callbackAvailable = napi_get_reference_value(context.env, context.callbackRef, &callback) == napi_ok &&
                                   callback != nullptr;
    if (callbackAvailable) {
        napi_value callbackArgs[1] = {nullptr};
        const bool resultCreated = PlayerNapiSerializer::CreatePlaybackResult(context.env, context.completion,
            context.structuredResult, callbackArgs[0]);
        if (resultCreated) {
            napi_call_function(context.env, nullptr, callback, 1, callbackArgs, nullptr);
        }
    }
    napi_close_handle_scope(context.env, scope);
}

void ExecuteCallbackWork(uv_work_t *work)
{
    (void)work;
}

void CompleteCallbackWork(uv_work_t *work, int status)
{
    (void)status;
    auto *context = static_cast<CallbackContext *>(work->data);
    InvokeJsCallback(*context);
    DestroyCallbackContext(context);
    delete work;
}

void Callback(void *asyncContext, const PlaybackCompletion &completion)
{
    auto *context = static_cast<CallbackContext *>(asyncContext);
    if (context == nullptr || context->env == nullptr) {
        DestroyCallbackContext(context);
        return;
    }
    context->completion = completion;

    uv_loop_s *loop = nullptr;
    napi_status status = napi_get_uv_event_loop(context->env, &loop);
    if (status != napi_ok || loop == nullptr) {
        AVCODEC_SAMPLE_LOGE("Get uv event loop failed");
        DestroyCallbackContext(context);
        return;
    }

    auto *work = new uv_work_t;
    work->data = context;
    int32_t ret = uv_queue_work(loop, work, ExecuteCallbackWork, CompleteCallbackWork);
    if (ret != 0) {
        AVCODEC_SAMPLE_LOGE("Queue play done callback failed, ret: %{public}d", ret);
        DestroyCallbackContext(context);
        delete work;
    }
}

napi_value StartPlaybackSync(napi_env env, SampleInfo &sampleInfo, napi_value callback, bool structuredResult)
{
    napi_value result = nullptr;
    auto asyncContext = std::make_unique<CallbackContext>();
    asyncContext->env = env;
    asyncContext->structuredResult = structuredResult;
    if (napi_create_reference(env, callback, 1, &asyncContext->callbackRef) != napi_ok) {
        napi_throw_error(env, nullptr, "Create play callback reference failed");
        return nullptr;
    }

    const auto session = GetNativePlayerSession(env);
    if (session == nullptr || session->seeking.load() || session->player.GetState() != PLAYER_STATE_IDLE) {
        AVCODEC_SAMPLE_LOGE("Player is not idle or is busy");
        Callback(asyncContext.release(), {});
        napi_get_boolean(env, false, &result);
        return result;
    }

    sampleInfo.playback.playDoneCallback = &Callback;
    sampleInfo.playback.playDoneCallbackData = asyncContext.get();
    bool completionOwned = false;
    const int32_t initRet = session->player.Init(sampleInfo, &completionOwned);
    int32_t startRet = initRet;
    if (initRet == AVCODEC_SAMPLE_ERR_OK) {
        asyncContext.release();
        startRet = session->player.Start();
    } else if (completionOwned) {
        asyncContext.release();
    } else {
        Callback(asyncContext.release(), {});
    }

    napi_get_boolean(env, startRet == AVCODEC_SAMPLE_ERR_OK, &result);
    return result;
}

void ExecuteStart(napi_env env, void *data)
{
    (void)env;
    auto *work = static_cast<AsyncStartWork *>(data);
    work->started = StartPlayerPlayback(*work->session, work->info, Callback, work->callback) ==
        AVCODEC_SAMPLE_ERR_OK;
    work->callback = nullptr;
    work->session->Finish();
}

void ResolveStart(napi_env env, napi_deferred deferred, bool started, bool completionOwned)
{
    napi_value result = nullptr;
    napi_value startedValue = nullptr;
    napi_value ownedValue = nullptr;
    if (napi_create_object(env, &result) == napi_ok &&
        napi_get_boolean(env, started, &startedValue) == napi_ok &&
        napi_get_boolean(env, completionOwned, &ownedValue) == napi_ok &&
        napi_set_named_property(env, result, "started", startedValue) == napi_ok &&
        napi_set_named_property(env, result, "completionOwned", ownedValue) == napi_ok) {
        napi_resolve_deferred(env, deferred, result);
    }
}

void CompleteStart(napi_env env, napi_status status, void *data)
{
    std::unique_ptr<AsyncStartWork> work(static_cast<AsyncStartWork *>(data));
    if (work->callback != nullptr) {
        work->session->Finish();
        Callback(work->callback, {});
        work->callback = nullptr;
    }
    ResolveStart(env, work->deferred, status == napi_ok && work->started, true);
    napi_delete_async_work(env, work->work);
}

void RejectStart(napi_env env, AsyncStartWork &work)
{
    if (work.session != nullptr) { work.session->Finish(); }
    DestroyCallbackContext(work.callback);
    work.callback = nullptr;
    if (work.work != nullptr) { napi_delete_async_work(env, work.work); }
    ResolveStart(env, work.deferred, false, false);
}

} // 匿名命名空间

napi_value PlayerNative::PlayAsync(napi_env env, napi_callback_info info)
{
    auto work = std::make_unique<AsyncStartWork>();
    napi_value callback = nullptr;
    if (!PlayerNapiParser::ParseStructuredPlayArguments(env, info, work->info, callback)) { return nullptr; }
    napi_value promise = nullptr;
    if (napi_create_promise(env, &work->deferred, &promise) != napi_ok) { return nullptr; }
    const auto session = GetNativePlayerSession(env);
    if (session == nullptr || session->player.GetState() != PLAYER_STATE_IDLE ||
        !session->Begin(NativePlayerSession::Operation::START)) {
        RejectStart(env, *work);
        return promise;
    }
    work->session = session;
    auto context = std::make_unique<CallbackContext>();
    context->env = env;
    context->structuredResult = true;
    work->callback = context.release();
    napi_value name = nullptr;
    if (napi_create_reference(env, callback, 1, &work->callback->callbackRef) != napi_ok ||
        napi_create_string_utf8(env, "PlayerStart", NAPI_AUTO_LENGTH, &name) != napi_ok ||
        napi_create_async_work(env, nullptr, name, ExecuteStart, CompleteStart, work.get(), &work->work) != napi_ok ||
        napi_queue_async_work(env, work->work) != napi_ok) {
        RejectStart(env, *work);
        return promise;
    }
    work.release();
    return promise;
}

napi_value PlayerNative::SetPlaybackSpeed(napi_env env, napi_callback_info info)
{
    double speed = 0;
    if (!PlayerNapiParser::ParseSpeed(env, info, speed)) {
        return nullptr;
    }
    if (Player *player = GetPlayer(env); player != nullptr) {
        player->SetSpeed(static_cast<float>(speed));
    }
    return nullptr;
}

napi_value PlayerNative::SetTransform(napi_env env, napi_callback_info info)
{
    int32_t transformHint = 0;
    if (!PlayerNapiParser::ParseTransform(env, info, transformHint)) {
        return nullptr;
    }
    if (Player *player = GetPlayer(env); player != nullptr) {
        player->SetTransform(transformHint);
    }
    return nullptr;
}

napi_value PlayerNative::SetSmartFluencyEnabled(napi_env env, napi_callback_info info)
{
    bool enabled = false;
    if (!PlayerNapiParser::ParseEnabled(env, info, enabled)) {
        return nullptr;
    }
    if (Player *player = GetPlayer(env); player != nullptr) {
        player->SetSmartFluencySupported(enabled);
    }
    return nullptr;
}

napi_value PlayerNative::OnThermalWarningReceived(napi_env env, napi_callback_info info)
{
    double ratio = 0;
    if (!PlayerNapiParser::ParseThermalRatio(env, info, ratio)) {
        return nullptr;
    }
    if (Player *player = GetPlayer(env); player != nullptr) {
        player->OnThermalWarningReceived(ratio);
    }
    return nullptr;
}

napi_value PlayerNative::OnThermalLevelRecovered(napi_env env, napi_callback_info info)
{
    (void)env;
    (void)info;
    if (Player *player = GetPlayer(env); player != nullptr) {
        player->OnThermalLevelRecovered();
    }
    return nullptr;
}

napi_value PlayerNative::SetBackgroundPlaybackEnabled(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    bool enabled = false;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != 1 ||
        napi_get_value_bool(env, args[0], &enabled) != napi_ok) {
        napi_throw_type_error(env, nullptr, "enabled must be a boolean");
        return nullptr;
    }
    if (Player *player = GetPlayer(env, true); player != nullptr) {
        player->SetBackgroundPlaybackEnabled(enabled);
    }
    return nullptr;
}

napi_value PlayerNative::SetAppBackground(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    bool background = false;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != 1 ||
        napi_get_value_bool(env, args[0], &background) != napi_ok) {
        napi_throw_type_error(env, nullptr, "background must be a boolean");
        return nullptr;
    }
    if (Player *player = GetPlayer(env, true); player != nullptr) {
        player->SetAppBackground(background);
    }
    return nullptr;
}

napi_value PlayerNative::Play(napi_env env, napi_callback_info info)
{
    SampleInfo sampleInfo;
    napi_value callback = nullptr;
    if (!PlayerNapiParser::ParseLegacyPlayArguments(env, info, sampleInfo, callback)) {
        return nullptr;
    }
    return StartPlaybackSync(env, sampleInfo, callback, false);
}

napi_value PlayerNative::SetVolume(napi_env env, napi_callback_info info)
{
    double volume = 1.0;
    if (!PlayerNapiParser::ParseVolume(env, info, volume)) {
        return nullptr;
    }
    if (Player *player = GetPlayer(env); player != nullptr) {
        player->SetVolume(static_cast<float>(volume));
    }
    return nullptr;
}

napi_value PlayerNative::PlayWithOptions(napi_env env, napi_callback_info info)
{
    SampleInfo sampleInfo;
    napi_value callback = nullptr;
    if (!PlayerNapiParser::ParseStructuredPlayArguments(env, info, sampleInfo, callback)) {
        return nullptr;
    }
    return StartPlaybackSync(env, sampleInfo, callback, true);
}

napi_value PlayerNative::Stop(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value result = nullptr;
    const auto session = GetNativePlayerSession(env);
    napi_get_boolean(env, session != nullptr && session->RequestStop(), &result);
    return result;
}

napi_value PlayerNative::Pause(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value result = nullptr;
    Player *player = GetPlayer(env);
    int32_t ret = player == nullptr ? AVCODEC_SAMPLE_ERR_ERROR : player->Pause();
    napi_get_boolean(env, ret == AVCODEC_SAMPLE_ERR_OK, &result);
    return result;
}

napi_value PlayerNative::Resume(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value result = nullptr;
    Player *player = GetPlayer(env);
    int32_t ret = player == nullptr ? AVCODEC_SAMPLE_ERR_ERROR : player->Resume();
    napi_get_boolean(env, ret == AVCODEC_SAMPLE_ERR_OK, &result);
    return result;
}

napi_value PlayerNative::SeekTo(napi_env env, napi_callback_info info)
{
    int64_t positionUs = 0;
    if (!PlayerNapiParser::ParseSeekPosition(env, info, positionUs)) {
        return nullptr;
    }
    napi_value result = nullptr;
    Player *player = GetPlayer(env);
    int32_t ret = player == nullptr ? AVCODEC_SAMPLE_ERR_ERROR : player->SeekTo(positionUs);
    napi_get_boolean(env, ret == AVCODEC_SAMPLE_ERR_OK, &result);
    return result;
}

napi_value PlayerNative::SelectAudioTrack(napi_env env, napi_callback_info info)
{
    int32_t trackIndex = -1;
    napi_value result = nullptr;
    if (!PlayerNapiParser::ParseTrackIndex(env, info, trackIndex)) {
        return nullptr;
    }
    Player *player = GetPlayer(env);
    const int32_t ret = player == nullptr ? AVCODEC_SAMPLE_ERR_ERROR : player->SelectAudioTrack(trackIndex);
    napi_get_boolean(env, ret == AVCODEC_SAMPLE_ERR_OK, &result);
    return result;
}

napi_value PlayerNative::GetState(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value result = nullptr;
    Player *player = GetPlayer(env, true);
    napi_create_int32(env, static_cast<int32_t>(player == nullptr ? PLAYER_STATE_IDLE : player->GetState()), &result);
    return result;
}

napi_value PlayerNative::GetPlaybackInfo(napi_env env, napi_callback_info info)
{
    (void)info;
    Player *player = GetPlayer(env, true);
    const PlaybackInfo playbackInfo = player == nullptr ? PlaybackInfo {} : player->GetPlaybackInfo();
    napi_value result = nullptr;
    if (!PlayerNapiSerializer::CreatePlaybackInfo(env, playbackInfo, result)) {
        napi_throw_error(env, nullptr, "Create playback info failed");
        return nullptr;
    }
    return result;
}

napi_value PlayerNative::GetCompletedPlaybackInfo(napi_env env, napi_callback_info info)
{
    (void)info;
    Player *player = GetPlayer(env, true);
    const PlaybackInfo playbackInfo = player == nullptr ? PlaybackInfo {} : player->GetCompletedPlaybackInfo();
    napi_value result = nullptr;
    if (!PlayerNapiSerializer::CreatePlaybackInfo(env, playbackInfo, result)) {
        napi_throw_error(env, nullptr, "Create completed playback info failed");
        return nullptr;
    }
    return result;
}

napi_value PlayerNative::GetMediaInfo(napi_env env, napi_callback_info info)
{
    (void)info;
    Player *player = GetPlayer(env);
    const MediaInfo mediaInfo = player == nullptr ? MediaInfo {} : player->GetMediaInfo();
    napi_value result = nullptr;
    if (!PlayerNapiSerializer::CreateMediaInfo(env, mediaInfo, result)) {
        napi_throw_error(env, nullptr, "Create media info failed");
        return nullptr;
    }
    return result;
}

napi_value PlayerNative::IsSmartFluencyAvailable(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value result = nullptr;
    Player *player = GetPlayer(env);
    napi_get_boolean(env, player != nullptr && player->IsSmartFluencyAvailable(), &result);
    return result;
}

EXTERN_C_START
static bool ExportPlayerMethods(napi_env env, napi_value exports)
{
    napi_property_descriptor classProp[] = {
        {"play", nullptr, PlayerNative::PlayWithOptions, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"playAsync", nullptr, PlayerNative::PlayAsync, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"playNative", nullptr, PlayerNative::Play, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stop", nullptr, PlayerNative::Stop, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"pause", nullptr, PlayerNative::Pause, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"resume", nullptr, PlayerNative::Resume, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"seekTo", nullptr, PlayerNative::SeekTo, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"seekToAsync", nullptr, SeekToAsync, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"fetchSeekPreview", nullptr, FetchSeekPreview, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"selectAudioTrack", nullptr, PlayerNative::SelectAudioTrack,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"selectAudioTrackAsync", nullptr, SelectAudioTrackAsync,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getState", nullptr, PlayerNative::GetState, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getPlaybackInfo", nullptr, PlayerNative::GetPlaybackInfo,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getCompletedPlaybackInfo", nullptr, PlayerNative::GetCompletedPlaybackInfo,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getMediaInfo", nullptr, PlayerNative::GetMediaInfo,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"checkVideoCapability", nullptr, DeviceCodecCapabilityNative::CheckVideo,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getDeviceCodecCapabilities", nullptr, DeviceCodecCapabilityNative::GetAll,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"isSmartFluencyAvailable", nullptr, PlayerNative::IsSmartFluencyAvailable,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setPlaybackSpeed", nullptr, PlayerNative::SetPlaybackSpeed,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setVolume", nullptr, PlayerNative::SetVolume,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setTransform", nullptr, PlayerNative::SetTransform, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setSmartFluencyEnabled", nullptr, PlayerNative::SetSmartFluencyEnabled,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"onThermalWarningReceived", nullptr, PlayerNative::OnThermalWarningReceived,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"onThermalLevelRecovered", nullptr, PlayerNative::OnThermalLevelRecovered,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setBackgroundPlaybackEnabled", nullptr, PlayerNative::SetBackgroundPlaybackEnabled,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setAppBackground", nullptr, PlayerNative::SetAppBackground,
            nullptr, nullptr, nullptr, napi_default, nullptr},
        {"requestFrameCapture", nullptr, PlayerNative::RequestFrameCapture, nullptr, nullptr, nullptr, napi_default,
            nullptr},
        {"getFrameCapture", nullptr, PlayerNative::GetFrameCapture, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    return napi_define_properties(env, exports, sizeof(classProp) / sizeof(classProp[0]), classProp) == napi_ok;
}

// 在独立工作线程上执行的入口单独导出，控制每个导出函数的长度。
static bool ExportWorkerMethods(napi_env env, napi_value exports)
{
    napi_property_descriptor workerProp[] = {
        {"extractEmbeddedSubtitle", nullptr, ExtractEmbeddedSubtitle, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"runDecoderReclaimDrill", nullptr, RunDecoderReclaimDrill, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getReclaimDrillProgress", nullptr, GetReclaimDrillProgress, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    return napi_define_properties(env, exports, sizeof(workerProp) / sizeof(workerProp[0]), workerProp) == napi_ok;
}

napi_value PlayerNative::RequestFrameCapture(napi_env env, napi_callback_info info)
{
    (void)info;
    if (Player *player = GetPlayer(env); player != nullptr) {
        player->RequestFrameCapture();
    }
    napi_value result = nullptr;
    (void)napi_get_undefined(env, &result);
    return result;
}

napi_value PlayerNative::GetFrameCapture(napi_env env, napi_callback_info info)
{
    (void)info;
    napi_value result = nullptr;
    std::vector<uint8_t> rgba;
    int32_t width = 0;
    int32_t height = 0;
    Player *player = GetPlayer(env);
    if (player == nullptr || !player->TakeFrameCapture(rgba, width, height)) {
        (void)napi_get_undefined(env, &result);
        return result;
    }
    napi_value pixels = nullptr;
    void *destination = nullptr;
    napi_value widthValue = nullptr;
    napi_value heightValue = nullptr;
    if (napi_create_object(env, &result) != napi_ok ||
        napi_create_arraybuffer(env, rgba.size(), &destination, &pixels) != napi_ok ||
        napi_create_int32(env, width, &widthValue) != napi_ok ||
        napi_create_int32(env, height, &heightValue) != napi_ok ||
        napi_set_named_property(env, result, "width", widthValue) != napi_ok ||
        napi_set_named_property(env, result, "height", heightValue) != napi_ok ||
        napi_set_named_property(env, result, "rgba", pixels) != napi_ok) {
        napi_value undefined = nullptr;
        (void)napi_get_undefined(env, &undefined);
        return undefined;
    }
    std::copy(rgba.begin(), rgba.end(), static_cast<uint8_t *>(destination));
    return result;
}

static napi_value Init(napi_env env, napi_value exports)
{
    auto *context = new NativePlayerContext;
    if (napi_set_instance_data(env, context, DestroyNativePlayerContext, nullptr) != napi_ok) {
        delete context;
        napi_throw_error(env, nullptr, "Set player instance data failed");
        return nullptr;
    }

    NativeXComponentSample::PluginManager::GetInstance()->Export(env, exports);
    if (!ExportPlayerMethods(env, exports) || !ExportWorkerMethods(env, exports) ||
        !PlayerNapiSerializer::ExportPlayerState(env, exports)) {
        napi_throw_error(env, nullptr, "Export player NAPI failed");
    }
    return exports;
}
EXTERN_C_END

static napi_module PlayerModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "player",
    .nm_priv = ((void *)0),
    .reserved = { 0 },
};

extern "C" __attribute__((constructor)) void RegisterPlayerModule(void)
{
    napi_module_register(&PlayerModule);
}
