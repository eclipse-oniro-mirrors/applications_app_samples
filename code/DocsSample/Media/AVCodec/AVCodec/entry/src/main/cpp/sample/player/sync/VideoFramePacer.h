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

#ifndef AVCODEC_VIDEO_FRAME_PACER_H
#define AVCODEC_VIDEO_FRAME_PACER_H

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>

namespace VideoFrameTiming {
inline constexpr double MIN_GAP_US = 10'000'000;
inline constexpr double MAX_GAP_US = 60'000'000;
inline constexpr double US_PER_SECOND = 1'000'000;
inline constexpr double NOMINAL_GAP_FRAMES = 4;
} // namespace VideoFrameTiming

// 仅由视频输出线程使用。PTS决定帧间隔，单调时钟负责等待，不受系统校时影响。
class VideoFramePacer {
public:
    using Clock = std::chrono::steady_clock;
    explicit VideoFramePacer(double frameRate = 0)
        : maxGapUs_(std::isfinite(frameRate) && frameRate > 0
            ? std::clamp(VideoFrameTiming::NOMINAL_GAP_FRAMES * VideoFrameTiming::US_PER_SECOND / frameRate,
                VideoFrameTiming::MIN_GAP_US, VideoFrameTiming::MAX_GAP_US)
            : VideoFrameTiming::MIN_GAP_US)
    {
    }

    void Reset() { initialized_ = false; }
    void SetRevision(uint64_t revision)
    {
        if (revision != revision_) {
            Reset();
            revision_ = revision;
        }
    }

    Clock::time_point Deadline(int64_t ptsUs, double speed, Clock::time_point now = Clock::now())
    {
        if (!std::isfinite(speed) || speed <= 0) {
            Reset();
            return now;
        }
        const double gapUs = static_cast<double>(ptsUs) - static_cast<double>(lastPtsUs_);
        if (!initialized_ || speed != speed_ || ptsUs < lastPtsUs_ || gapUs > maxGapUs_) {
            return Reanchor(ptsUs, speed, now);
        }
        lastPtsUs_ = ptsUs;
        const auto elapsed = std::chrono::duration<double, std::micro>(
            (static_cast<double>(ptsUs) - static_cast<double>(anchorPtsUs_)) / speed_);
        using Microseconds = std::chrono::duration<double, std::micro>;
        const auto maxElapsed = Microseconds(Clock::duration::max());
        const auto available = maxElapsed - Microseconds(anchorTime_.time_since_epoch());
        if (!std::isfinite(elapsed.count()) || elapsed >= std::min(available, maxElapsed)) {
            return Reanchor(ptsUs, speed, now);
        }
        return anchorTime_ + std::chrono::duration_cast<Clock::duration>(elapsed);
    }

private:
    Clock::time_point Reanchor(int64_t ptsUs, double speed, Clock::time_point now)
    {
        anchorPtsUs_ = ptsUs;
        lastPtsUs_ = ptsUs;
        anchorTime_ = now;
        speed_ = speed;
        initialized_ = true;
        return now;
    }

    const double maxGapUs_;
    bool initialized_ = false;
    uint64_t revision_ = 0;
    double speed_ = 1;
    int64_t anchorPtsUs_ = 0;
    int64_t lastPtsUs_ = 0;
    Clock::time_point anchorTime_;
};

#endif
