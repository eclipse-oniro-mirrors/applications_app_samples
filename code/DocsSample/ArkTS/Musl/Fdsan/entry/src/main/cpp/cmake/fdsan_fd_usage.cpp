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

// [Start fdsan_fd_usage]
#define TEMP_FILE "/data/local/tmp/test.txt"

void GoodWriteFdsanFd()
{
    FdsanFd fd(open("/dev/null", O_WRONLY));
    if (fd.Get() == -1) {
        OH_LOG_ERROR(LOG_APP, "open failed errno=%d", errno);
        return;
    }
    ssize_t ret = write(fd.Get(), "fdsan test\n", 11);
    if (ret == -1) {
        OH_LOG_ERROR(LOG_APP, "write failed errno=%d", errno);
    }
    fd.Reset();
}
// [End fdsan_fd_usage]
