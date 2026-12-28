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
#include <unistd.h>
#include <fcntl.h>
#include <hilog/log.h>
#include <vector>
#include <thread>
#include <cstdio>
#include <cerrno>
#include <utility>

#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0x3200
#define LOG_TAG "MY_TAG"
#undef LOG_TAG
#define LOG_TAG "[Sample_Musl]"

#define TEMP_FILE "/data/local/tmp/test.txt"
#define SLEEP_TIME_SHORT 1
#define SLEEP_TIME_MEDIUM 2
#define SLEEP_TIME_LONG 3
#define BUFFER_SIZE 11

// NAPI wrapper for fdsan_double_close_demo
void GoodWrite()
{
    sleep(SLEEP_TIME_SHORT);
    int fd = open("log", O_WRONLY | O_APPEND);
    if (fd == -1) {
        OH_LOG_ERROR(LOG_APP, "open failed errno=%d", errno);
        return;
    }
    sleep(SLEEP_TIME_LONG);
    ssize_t ret = write(fd, "fdsan test\n", BUFFER_SIZE);
    if (ret == -1) {
        OH_LOG_ERROR(LOG_APP, "good write but failed?!");
    }
    close(fd);
}

void BadClose()
{
    int fd = open("/dev/null", O_RDONLY);
    close(fd);
    sleep(SLEEP_TIME_MEDIUM);
    close(fd);
}

void FunctionalTest()
{
    std::vector<std::thread> threads;
    for (auto function : { GoodWrite, BadClose }) {
        threads.emplace_back(function);
    }
    for (auto& thread : threads) {
        thread.join();
    }
}

// NAPI wrapper for fdsan_fopen_example
void GoodWriteFopen()
{
    FILE *f = fopen(TEMP_FILE, "w+");
    if (f == nullptr) {
        OH_LOG_ERROR(LOG_APP, "fopen failed errno=%d", errno);
        return;
    }
    int ret = fprintf(f, "fdsan test %d\n", BUFFER_SIZE);
    if (ret < 0) {
        OH_LOG_ERROR(LOG_APP, "fprintf failed errno=%d", errno);
    }
    if (fclose(f) != 0) {
        OH_LOG_ERROR(LOG_APP, "fclose failed errno=%d", errno);
    }
}

// NAPI wrapper for fdsan_fd_struct + fdsan_fd_usage
struct FdsanFd {
    FdsanFd() = default;

    explicit FdsanFd(int fd)
    {
        Reset(fd);
    }

    FdsanFd(const FdsanFd& copy) = delete;
    FdsanFd(FdsanFd&& move)
    {
        *this = std::move(move);
    }

    ~FdsanFd()
    {
        Reset();
    }

    FdsanFd& operator=(const FdsanFd& copy) = delete;
    FdsanFd& operator=(FdsanFd&& move)
    {
        if (this == &move) {
            return *this;
        }
        Reset();
        if (move.fd != -1) {
            fd = move.fd;
            move.fd = -1;
            ExchangeTag(fd, move.Tag(), Tag());
        }
        return *this;
    }

    int Get() const
    {
        return fd;
    }

    void Reset(int newFd = -1)
    {
        if (fd != -1) {
            Close(fd, Tag());
            fd = -1;
        }
        if (newFd != -1) {
            fd = newFd;
            ExchangeTag(fd, 0, Tag());
        }
    }

  private:
    int fd = -1;

    uint64_t Tag() const
    {
        return reinterpret_cast<uint64_t>(this);
    }

    static void ExchangeTag(int fdHandle, uint64_t oldTag, uint64_t newTag)
    {
        if (&fdsan_exchange_owner_tag) {
            fdsan_exchange_owner_tag(fdHandle, oldTag, newTag);
        }
    }

    static int Close(int fdHandle, uint64_t tag)
    {
        if (&fdsan_close_with_tag) {
            return fdsan_close_with_tag(fdHandle, tag);
        }
        return -1;
    }
};

void GoodWriteFdsanFd()
{
    FdsanFd fd(open("/dev/null", O_WRONLY));
    if (fd.Get() == -1) {
        OH_LOG_ERROR(LOG_APP, "open failed errno=%d", errno);
        return;
    }
    ssize_t ret = write(fd.Get(), "fdsan test\n", BUFFER_SIZE);
    if (ret == -1) {
        OH_LOG_ERROR(LOG_APP, "write failed errno=%d", errno);
    }
    fd.Reset();
}

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"functionalTest", // 调用将触发fdsan检测并终止进程
         nullptr,
         [](napi_env, napi_callback_info) -> napi_value {
             FunctionalTest();
             return nullptr;
         },
         nullptr, nullptr, nullptr, napi_default, nullptr},
        {"goodWriteFopen",
         nullptr,
         [](napi_env, napi_callback_info) -> napi_value {
             GoodWriteFopen();
             return nullptr;
         },
         nullptr, nullptr, nullptr, napi_default, nullptr},
        {"goodWriteFdsanFd",
         nullptr,
         [](napi_env, napi_callback_info) -> napi_value {
             GoodWriteFdsanFd();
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
