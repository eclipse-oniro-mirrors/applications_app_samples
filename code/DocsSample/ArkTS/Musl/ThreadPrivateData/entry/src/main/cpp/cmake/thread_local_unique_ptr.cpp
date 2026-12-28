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

// [Start thread_local_unique_ptr]
#include <memory>
#include <new>

struct ThreadContext {
    unsigned int requestCount = 0;
};

static std::unique_ptr<ThreadContext>& CurrentContext()
{
    // 每个线程独立持有一份，按需创建，线程退出时自动释放。
    static thread_local std::unique_ptr<ThreadContext> tlsContext;
    return tlsContext;
}

ThreadContext *GetOrCreateContext()
{
    auto& ctx = CurrentContext();
    if (!ctx) {
        // 首次调用时创建实例；分配失败返回空指针，由调用方检查。
        ctx.reset(new (std::nothrow) ThreadContext);
    }
    return ctx.get();
}

void ResetCurrentContext()
{
    // 只清理调用线程的实例，外部持有的指针立即失效。
    CurrentContext().reset();
}
// [End thread_local_unique_ptr]
