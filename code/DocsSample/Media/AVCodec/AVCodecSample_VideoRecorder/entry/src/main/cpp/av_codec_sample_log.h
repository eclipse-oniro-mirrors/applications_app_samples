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

#ifndef AVCODEC_VIDEO_RECORDER_LOG_H
#define AVCODEC_VIDEO_RECORDER_LOG_H

#include <cstdint>
#include <hilog/log.h>

namespace VideoRecorder {
constexpr unsigned int RECORDER_LOG_DOMAIN = 0xD001;
constexpr char RECORDER_LOG_TAG[] = "[Sample_videorecorder]";

inline bool CheckResult(int32_t result, const char *operation)
{
    if (result != 0) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, RECORDER_LOG_DOMAIN, RECORDER_LOG_TAG,
            "%{public}s failed: %{public}d", operation, result);
    }
    return result == 0;
}
} // namespace VideoRecorder

#endif
