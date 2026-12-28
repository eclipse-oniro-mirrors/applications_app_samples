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

// [Start thread_local_after]
#include <cerrno>
#include <iostream>
#include <thread>

struct ThreadContext {
    unsigned int requestCount = 0;
};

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
    // 同一线程再次调用，返回同一实例，计数继续累计；此演示路径不会失败，故省略返回值检查。
    GetThreadContext(&ctx);
    ctx->requestCount++;
    return ctx->requestCount;
}

int main()
{
    unsigned int countMain = CountRequests();
    unsigned int count1 = 0;
    unsigned int count2 = 0;
    std::thread t1([&count1] { count1 = CountRequests(); });
    std::thread t2([&count2] { count2 = CountRequests(); });
    t1.join();
    t2.join();

    std::cout << "main: count=" << countMain << std::endl;
    std::cout << "thread-1: count=" << count1 << std::endl;
    std::cout << "thread-2: count=" << count2 << std::endl;
    return 0;
}
// [End thread_local_after]
