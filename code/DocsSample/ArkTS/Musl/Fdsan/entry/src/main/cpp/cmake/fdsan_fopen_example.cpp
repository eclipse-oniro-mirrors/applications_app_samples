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

#include <hilog/log.h>
// [Start fdsan_fopen_example]
#include <cstdio>
#include <cerrno>
#define TEMP_FILE "/data/local/tmp/test.txt"

void GoodWriteFopen()
{
    FILE *f = fopen(TEMP_FILE, "w+");
    if (f == nullptr) {
        OH_LOG_ERROR(LOG_APP, "fopen failed errno=%d", errno);
        return;
    }
    int ret = fprintf(f, "fdsan test %d\n", 11);
    if (ret < 0) {
        OH_LOG_ERROR(LOG_APP, "fprintf failed errno=%d", errno);
    }
    if (fclose(f) != 0) {
        OH_LOG_ERROR(LOG_APP, "fclose failed errno=%d", errno);
    }
}
// [End fdsan_fopen_example]
