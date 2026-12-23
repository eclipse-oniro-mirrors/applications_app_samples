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

#include "napi/native_api.h"
#include <cerrno>
#include <thread>
#include <memory>
#undef LOG_TAG
#define LOG_TAG "[Sample_Musl]"

struct ThreadContext {
    unsigned int requestCount = 0;
};

// NAPI wrapper for thread_local_after
int GetThreadContext(ThreadContext **out)
{
    if (out == nullptr) {
        return EINVAL;
    }
    static thread_local ThreadContext context{};
    *out = &context;
    return 0;
}

static unsigned int CountRequests()
{
    ThreadContext *ctx = nullptr;
    if (GetThreadContext(&ctx) != 0) {
        return 0;
    }
    ctx->requestCount++;
    // thread_local 已初始化，此处忽略返回值
    GetThreadContext(&ctx);
    ctx->requestCount++;
    return ctx->requestCount;
}

// NAPI wrapper for thread_local_resource
__attribute__((unused)) static std::unique_ptr<ThreadContext>& CurrentContext()
{
    static thread_local std::unique_ptr<ThreadContext> tlsContext;
    return tlsContext;
}

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"countRequests",
         nullptr,
         [](napi_env, napi_callback_info) -> napi_value {
             unsigned int countMain = CountRequests();
             (void)countMain;
             unsigned int count1 = 0;
             unsigned int count2 = 0;
             std::thread t1([&count1] { count1 = CountRequests(); });
             std::thread t2([&count2] { count2 = CountRequests(); });
             t1.join();
             t2.join();
             return nullptr;
         },
         nullptr, nullptr, nullptr, napi_default, nullptr}};
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module demoModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "entry",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterEntryModule(void) { napi_module_register(&demoModule); }
