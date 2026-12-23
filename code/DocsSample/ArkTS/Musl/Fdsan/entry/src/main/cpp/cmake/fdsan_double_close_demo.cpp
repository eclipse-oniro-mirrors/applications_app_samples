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

// [Start fdsan_double_close_demo]
#include <unistd.h>
#include <fcntl.h>
#include <hilog/log.h>
#include <vector>
#include <thread>
#include <cerrno>

#define SLEEP_TIME_SHORT 1
#define SLEEP_TIME_MEDIUM 2
#define SLEEP_TIME_LONG 3
#define BUFFER_SIZE 11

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
    // 预期此处close会被fdsan检测到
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

int main()
{
    FunctionalTest();
    return 0;
}
// [End fdsan_double_close_demo]
