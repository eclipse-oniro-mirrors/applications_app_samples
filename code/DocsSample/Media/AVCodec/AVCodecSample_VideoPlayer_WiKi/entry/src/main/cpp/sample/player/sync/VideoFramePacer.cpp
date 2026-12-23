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

#include "VideoFramePacer.h"

#include <algorithm>
#include <ctime>
#include <limits>
#include "av_codec_sample_log.h"

namespace VideoPlayerWiki {
namespace {
using namespace std::chrono_literals;
using Nanoseconds = std::chrono::nanoseconds;

constexpr int64_t NS_PER_SECOND = 1'000'000'000;
constexpr int64_t NS_PER_MICROSECOND = 1'000;
constexpr auto MAX_FRAME_WAIT = 10s;
constexpr auto SURFACE_SUBMIT_LEAD = 4ms;
constexpr auto SURFACE_TAIL_TIME = 34ms;

int64_t MonotonicTimeNs()
{
    timespec now {};
    if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
        return 0;
    }
    return now.tv_sec * NS_PER_SECOND + now.tv_nsec;
}
} // namespace

bool VideoFramePacer::WaitForFrame(int64_t ptsUs, bool directSurface, CodecUserData &data, int64_t &presentTimeNs)
{
    const int64_t nowNs = MonotonicTimeNs();
    if (nowNs == 0) {
        return false;
    }
    ptsUs = std::max<int64_t>(0, ptsUs);
    if (initialTimeNs_ == 0) {
        initialPtsUs_ = ptsUs;
        initialTimeNs_ = nowNs;
    }
    const int64_t elapsedUs = std::max<int64_t>(0, ptsUs - initialPtsUs_);
    if (elapsedUs > (std::numeric_limits<int64_t>::max() - initialTimeNs_) / NS_PER_MICROSECOND) {
        return false;
    }
    presentTimeNs = initialTimeNs_ + elapsedUs * NS_PER_MICROSECOND;
    const auto waitFor = Nanoseconds(presentTimeNs - nowNs);
    if (waitFor > MAX_FRAME_WAIT) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, PLAYER_LOG_DOMAIN, PLAYER_LOG_TAG,
            "Video presentation time is too far ahead of the playback clock");
        return false;
    }
    const auto lead = directSurface ? SURFACE_SUBMIT_LEAD : 0ms;
    return data.WaitUntil(CodecUserData::Clock::now() + std::max(Nanoseconds::zero(), waitFor - lead));
}

void VideoFramePacer::RecordSurfaceFrame(int64_t presentTimeNs)
{
    const int64_t nowNs = MonotonicTimeNs();
    const auto waitFor = Nanoseconds(nowNs > 0 ? std::max<int64_t>(0, presentTimeNs - nowNs) : 0);
    surfaceTail_ = CodecUserData::Clock::now() + waitFor + SURFACE_TAIL_TIME;
}

bool VideoFramePacer::WaitForSurfaceTail(CodecUserData &data) const
{
    return data.WaitUntil(surfaceTail_);
}
} // namespace VideoPlayerWiki
