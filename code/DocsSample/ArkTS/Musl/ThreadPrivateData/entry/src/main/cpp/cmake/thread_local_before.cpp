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

// [Start thread_local_before]
#include <cerrno>
#include <new>
#include <pthread.h>

struct ThreadContext {
    unsigned int requestCount = 0;
};

// 整个模块共用一个 key；pthread_once 保证只创建一次。
static pthread_once_t g_once = PTHREAD_ONCE_INIT;
static pthread_key_t g_contextKey;
static int g_keyError;

// 线程退出时被调用，释放该线程关联的实例。
static void DestroyContext(void *value)
{
    delete static_cast<ThreadContext *>(value);
}

static void CreateContextKey()
{
    g_keyError = pthread_key_create(&g_contextKey, DestroyContext);
}

int GetThreadContext(ThreadContext **out)
{
    if (out == nullptr) {
        return EINVAL;
    }
    *out = nullptr;
    int ret = pthread_once(&g_once, CreateContextKey);
    if (ret != 0 || g_keyError != 0) {
        return ret != 0 ? ret : g_keyError;
    }
    auto* context = static_cast<ThreadContext *>(pthread_getspecific(g_contextKey));
    if (context == nullptr) {
        // 当前线程首次访问时创建实例。
        context = new (std::nothrow) ThreadContext{};
        if (context == nullptr) {
            return ENOMEM;
        }
        ret = pthread_setspecific(g_contextKey, context);
        if (ret != 0) {
            // 登记失败时回滚，避免泄漏。
            delete context;
            return ret;
        }
    }
    *out = context;
    return 0;
}
// [End thread_local_before]
