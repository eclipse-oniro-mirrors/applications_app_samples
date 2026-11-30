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

#include <algorithm>
#include <array>
#include <cmath>
#include <fcntl.h>
#include <limits>
#include <new>
#include <unistd.h>

#include "sample/player/output/video/SeekPreviewFrame.h"

namespace {
constexpr double MAX_SAFE_JS_INTEGER = 9'007'199'254'740'991.0;
constexpr int32_t MAX_PREVIEW_SIDE = 1'024;

struct PreviewWork {
    SeekPreviewRequest request;
    SeekPreviewFrame frame;
    std::weak_ptr<NativePlayerSession> session;
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;

    ~PreviewWork()
    {
        if (request.fd >= 0) {
            close(request.fd);
        }
        if (auto owner = session.lock()) {
            owner->FinishSeekPreview();
        }
    }
};

bool ParsePreviewRequest(napi_env env, napi_callback_info info, SeekPreviewRequest &request)
{
    enum ArgumentIndex { FD, OFFSET, LENGTH, TIME_US, WIDTH, HEIGHT, COUNT };
    std::array<napi_value, COUNT> args {};
    size_t argc = args.size();
    if (napi_get_cb_info(env, info, &argc, args.data(), nullptr, nullptr) != napi_ok || argc != args.size()) {
        return false;
    }
    std::array<double, COUNT> values {};
    for (size_t i = 0; i < values.size(); ++i) {
        double &value = values[i];
        if (napi_get_value_double(env, args[i], &value) != napi_ok || !std::isfinite(value) ||
            value < 0 || value > MAX_SAFE_JS_INTEGER || std::floor(value) != value) {
            return false;
        }
    }
    if (values[FD] > std::numeric_limits<int32_t>::max() || values[LENGTH] <= 0 ||
        values[WIDTH] <= 0 || values[WIDTH] > MAX_PREVIEW_SIDE || values[HEIGHT] <= 0 ||
        values[HEIGHT] > MAX_PREVIEW_SIDE) {
        return false;
    }
    request = {static_cast<int32_t>(values[FD]), static_cast<int64_t>(values[OFFSET]),
        static_cast<int64_t>(values[LENGTH]), static_cast<int64_t>(values[TIME_US]),
        static_cast<int32_t>(values[WIDTH]), static_cast<int32_t>(values[HEIGHT])};
    return true;
}

void ExecutePreview(napi_env env, void *data)
{
    (void)env;
    auto &work = *static_cast<PreviewWork *>(data);
    try {
        auto session = work.session.lock();
        if (session == nullptr) {
            return;
        }
        const auto stream = session->player.GetElementaryPreviewSource(work.request.fd,
            work.request.offset, work.request.length);
        session.reset();
        if (stream == nullptr || !DecodeSeekPreviewFrame(*stream, work.request, work.frame)) {
            work.frame = {};
        }
    } catch (const std::bad_alloc &) {
        work.frame = {};
    }
}

napi_value CreatePreviewResult(napi_env env, const SeekPreviewFrame &frame)
{
    if (frame.rgba.empty()) {
        return nullptr;
    }
    napi_value result = nullptr;
    napi_value rgba = nullptr;
    napi_value width = nullptr;
    napi_value height = nullptr;
    void *destination = nullptr;
    if (napi_create_object(env, &result) != napi_ok ||
        napi_create_int32(env, frame.width, &width) != napi_ok ||
        napi_create_int32(env, frame.height, &height) != napi_ok ||
        napi_create_arraybuffer(env, frame.rgba.size(), &destination, &rgba) != napi_ok ||
        destination == nullptr ||
        napi_set_named_property(env, result, "width", width) != napi_ok ||
        napi_set_named_property(env, result, "height", height) != napi_ok ||
        napi_set_named_property(env, result, "rgba", rgba) != napi_ok) {
        return nullptr;
    }
    std::copy(frame.rgba.begin(), frame.rgba.end(), static_cast<uint8_t *>(destination));
    return result;
}

void ResolvePreview(napi_env env, napi_deferred deferred, napi_value result = nullptr)
{
    if (result == nullptr && napi_get_undefined(env, &result) != napi_ok) {
        return;
    }
    (void)napi_resolve_deferred(env, deferred, result);
}

void CompletePreview(napi_env env, napi_status status, void *data)
{
    const std::unique_ptr<PreviewWork> work(static_cast<PreviewWork *>(data));
    ResolvePreview(env, work->deferred, status == napi_ok ? CreatePreviewResult(env, work->frame) : nullptr);
    (void)napi_delete_async_work(env, work->work);
}

bool QueuePreview(napi_env env, PreviewWork &work)
{
    napi_value name = nullptr;
    if (napi_create_string_utf8(env, "SeekPreview", NAPI_AUTO_LENGTH, &name) != napi_ok ||
        napi_create_async_work(env, nullptr, name, ExecutePreview, CompletePreview, &work, &work.work) != napi_ok) {
        return false;
    }
    if (napi_queue_async_work(env, work.work) != napi_ok) {
        (void)napi_delete_async_work(env, work.work);
        return false;
    }
    return true;
}
} // 匿名命名空间

napi_value FetchSeekPreview(napi_env env, napi_callback_info info)
{
    SeekPreviewRequest request;
    const bool valid = ParsePreviewRequest(env, info, request);
    napi_value promise = nullptr;
    napi_deferred deferred = nullptr;
    if (napi_create_promise(env, &deferred, &promise) != napi_ok) {
        return nullptr;
    }
    if (!valid) {
        ResolvePreview(env, deferred);
        return promise;
    }
    try {
        const auto session = GetNativePlayerSession(env);
        if (session == nullptr) {
            ResolvePreview(env, deferred);
            return promise;
        }
        auto work = std::make_unique<PreviewWork>();
        if (!session->TryBeginSeekPreview()) {
            ResolvePreview(env, deferred);
            return promise;
        }
        work->deferred = deferred;
        // work销毁时先关闭副本，再释放同一会话的预览名额。
        work->session = session;
        work->request = request;
        // JS侧可以在调用结束后关闭原fd，工作线程使用自己的副本。
        work->request.fd = fcntl(request.fd, F_DUPFD_CLOEXEC, 0);
        if (work->request.fd >= 0 && QueuePreview(env, *work)) {
            (void)work.release();
            return promise;
        }
    } catch (const std::bad_alloc &) {
        ResolvePreview(env, deferred);
        return promise;
    }
    ResolvePreview(env, deferred);
    return promise;
}
