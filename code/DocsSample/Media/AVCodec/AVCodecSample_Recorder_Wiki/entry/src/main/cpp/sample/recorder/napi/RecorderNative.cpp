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

#include "Recorder.h"

#include <array>
#include <memory>
#include <napi/native_api.h>
#include <new>
#include <string>

namespace {
enum class Operation { OPEN, START, STOP, CLOSE };
enum StartArgument : size_t { FD, SYNCHRONOUS, SURFACE, ARGUMENT_COUNT };

struct CameraWork {
    napi_deferred deferred = nullptr;
    napi_async_work work = nullptr;
    Operation operation;
    std::string previewId;
    int32_t fd = -1;
    bool synchronous = false;
    bool surface = true;
    bool success = false;
};

// 异步工作项串行取得相机和录制会话。主线程只维护提交门控。
RecorderWiki::CameraSession g_camera;
std::unique_ptr<RecorderWiki::Recorder> g_recorder;
bool g_pending = false;

void Resolve(napi_env env, napi_deferred deferred, bool success)
{
    napi_value result = nullptr;
    if (napi_get_boolean(env, success, &result) == napi_ok) {
        napi_resolve_deferred(env, deferred, result);
    }
}

bool StartRecording(const CameraWork &job)
{
    if (g_recorder != nullptr) {
        return false;
    }
    auto recorder = std::make_unique<RecorderWiki::Recorder>();
    if (!recorder->Start(job.fd, g_camera, job.synchronous, job.surface)) {
        return false;
    }
    g_recorder = std::move(recorder);
    return true;
}

bool StopRecording()
{
    auto recorder = std::move(g_recorder);
    return recorder != nullptr && recorder->Stop();
}

void Execute(napi_env, void *data)
{
    auto &job = *static_cast<CameraWork *>(data);
    try {
        switch (job.operation) {
            case Operation::OPEN:
                job.success = g_camera.Open(job.previewId);
                break;
            case Operation::START:
                job.success = StartRecording(job);
                break;
            case Operation::STOP:
                job.success = StopRecording();
                break;
            case Operation::CLOSE:
                if (g_recorder != nullptr) {
                    StopRecording();
                }
                g_camera.Close();
                job.success = true;
                break;
        }
    } catch (const std::bad_alloc &) {
        job.success = false;
    }
}

void Complete(napi_env env, napi_status status, void *data)
{
    const std::unique_ptr<CameraWork> job(static_cast<CameraWork *>(data));
    g_pending = false;
    napi_delete_async_work(env, job->work);
    Resolve(env, job->deferred, status == napi_ok && job->success);
}

bool ReadPreviewId(napi_env env, napi_callback_info info, std::string &previewId)
{
    constexpr size_t bufferSize = 24;
    std::array<char, bufferSize> id {};
    napi_value arg = nullptr;
    size_t count = 1;
    size_t length = 0;
    if (napi_get_cb_info(env, info, &count, &arg, nullptr, nullptr) != napi_ok || count != 1 ||
        napi_get_value_string_utf8(env, arg, id.data(), id.size(), &length) != napi_ok ||
        length == 0 || length == id.size() - 1) {
        return false;
    }
    previewId.assign(id.data(), length);
    return true;
}

bool ReadStart(napi_env env, napi_callback_info info, CameraWork &job)
{
    size_t count = ARGUMENT_COUNT;
    napi_value args[ARGUMENT_COUNT] {};
    return napi_get_cb_info(env, info, &count, args, nullptr, nullptr) == napi_ok && count == ARGUMENT_COUNT &&
        napi_get_value_int32(env, args[FD], &job.fd) == napi_ok && job.fd >= 0 &&
        napi_get_value_bool(env, args[SYNCHRONOUS], &job.synchronous) == napi_ok &&
        napi_get_value_bool(env, args[SURFACE], &job.surface) == napi_ok;
}

bool Enqueue(napi_env env, CameraWork &job)
{
    napi_value label = nullptr;
    if (napi_create_string_utf8(env, "RecorderCamera", NAPI_AUTO_LENGTH, &label) != napi_ok ||
        napi_create_async_work(env, nullptr, label, Execute, Complete, &job, &job.work) != napi_ok) {
        return false;
    }
    if (napi_queue_async_work(env, job.work) != napi_ok) {
        napi_delete_async_work(env, job.work);
        return false;
    }
    g_pending = true;
    return true;
}

napi_value Submit(napi_env env, napi_callback_info info, Operation operation)
{
    napi_deferred deferred = nullptr;
    napi_value promise = nullptr;
    if (napi_create_promise(env, &deferred, &promise) != napi_ok) {
        return nullptr;
    }
    if (!g_pending) {
        try {
            auto job = std::make_unique<CameraWork>();
            job->operation = operation;
            job->deferred = deferred;
            if ((operation != Operation::OPEN || ReadPreviewId(env, info, job->previewId)) &&
                (operation != Operation::START || ReadStart(env, info, *job)) && Enqueue(env, *job)) {
                job.release();
                return promise;
            }
        } catch (const std::bad_alloc &) {
            // 分配失败时未提交工作，调用方可以再次尝试。
        }
    }
    Resolve(env, deferred, false);
    return promise;
}

napi_value Open(napi_env env, napi_callback_info info)
{
    return Submit(env, info, Operation::OPEN);
}

napi_value Start(napi_env env, napi_callback_info info)
{
    return Submit(env, info, Operation::START);
}

napi_value Stop(napi_env env, napi_callback_info info)
{
    return Submit(env, info, Operation::STOP);
}

napi_value Close(napi_env env, napi_callback_info info)
{
    return Submit(env, info, Operation::CLOSE);
}

napi_value Init(napi_env env, napi_value exports)
{
    const napi_property_descriptor methods[] = {
        {"openPreview", nullptr, Open, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"start", nullptr, Start, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stop", nullptr, Stop, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"closePreview", nullptr, Close, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(methods) / sizeof(methods[0]), methods);
    return exports;
}

napi_module g_recorderModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "recorder",
    .nm_priv = nullptr,
    .reserved = {0},
};
} // namespace

extern "C" __attribute__((constructor)) void RegisterRecorderModule()
{
    napi_module_register(&g_recorderModule);
}
