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

#include "Player.h"
#include <atomic>
#include <chrono>
#include <cinttypes>
#include <cstdio>
#include <fcntl.h>
#include <memory>
#include <native_image/native_image.h>
#include <string_view>
#include <sys/stat.h>
#include <thread>
#include <unistd.h>

namespace {
using Clock = std::chrono::steady_clock;
using namespace std::chrono_literals;
constexpr auto PROBE_TIMEOUT = 65s;
constexpr auto POLL_INTERVAL = 2ms;
constexpr int32_t WINDOW_WIDTH = 720;
constexpr int32_t WINDOW_HEIGHT = 1280;
constexpr int REQUIRED_ARGUMENTS = 4;
constexpr int REPLAY_ARGUMENTS = 5;
constexpr int REPLAY_ROUNDS = 2;

struct ProbeResources {
    int fd = -1;
    OH_NativeImage *image = nullptr;

    ~ProbeResources()
    {
        if (image != nullptr) {
            OH_NativeImage_Destroy(&image);
        }
        if (fd >= 0) {
            close(fd);
        }
    }
};

struct ProbeCompletion {
    std::atomic<bool> finished {false};
    bool passed = false;
};

struct ProbeFrameCount {
    std::atomic<bool> done {false};
    uint64_t acquired = 0;
};

void OnPlaybackCompleted(void *context, const PlaybackCompletion &result)
{
    auto *completion = static_cast<ProbeCompletion *>(context);
    completion->passed = result.success && result.reason == PlaybackCompletionReason::COMPLETED &&
        !result.rendererReleasePending;
    completion->finished.store(true);
}

uint64_t ConsumeFrames(OH_NativeImage *image, const std::atomic<bool> &done)
{
    uint64_t count = 0;
    bool drained = false;
    while (!drained) {
        OHNativeWindowBuffer *buffer = nullptr;
        int32_t fence = -1;
        if (OH_NativeImage_AcquireNativeWindowBuffer(image, &buffer, &fence) == 0 && buffer != nullptr) {
            if (OH_NativeImage_ReleaseNativeWindowBuffer(image, buffer, fence) == 0) {
                ++count;
            }
            continue;
        }
        drained = done.load();
        if (!drained) {
            std::this_thread::sleep_for(POLL_INTERVAL);
        }
    }
    return count;
}

bool RunPlayback(Player &player, SampleInfo &config, ProbeCompletion &completion, PlaybackInfo &info)
{
    completion.passed = false;
    completion.finished.store(false);
    config.playback.playDoneCallbackData = &completion;
    config.playback.playDoneCallback = OnPlaybackCompleted;
    const int32_t initResult = player.Init(config);
    const int32_t startResult = initResult == 0 ? player.Start() : initResult;
    const auto deadline = Clock::now() + PROBE_TIMEOUT;
    while (startResult == 0 && !completion.finished.load() && Clock::now() < deadline) {
        std::this_thread::sleep_for(POLL_INTERVAL);
    }
    if (!completion.finished.load() && player.GetState() != PLAYER_STATE_IDLE) {
        player.Stop();
    }
    const bool finished = completion.finished.load();
    const bool completed = finished && completion.passed;
    info = finished ? player.GetCompletedPlaybackInfo() : player.GetPlaybackInfo();
    std::printf("init=%d start=%d failure_stage=%s failure_code=%d\n",
        initResult, startResult, info.failure.stage.c_str(), info.failure.code);
    return completed;
}

void ReportDecoder(const PlaybackDiagnosticsInfo &diagnostics)
{
    int64_t firstFrame = -1;
    for (const auto &event : diagnostics.events) {
        if (event.stage == "video.first.submit") {
            firstFrame = event.elapsedUs;
            break;
        }
    }
    std::printf("MEDIA_DIAGNOSTICS first_frame_us=%" PRId64 " decoder=%s\n", firstFrame,
        diagnostics.observedConfiguration.c_str());
}

bool ProbeRound(Player &player, SampleInfo &config, ProbeCompletion &completion, OH_NativeImage *image, int round)
{
    const auto frames = std::make_shared<ProbeFrameCount>();
    std::thread consumer([image, frames]() {
        frames->acquired = ConsumeFrames(image, frames->done);
    });
    PlaybackInfo info;
    const bool completed = RunPlayback(player, config, completion, info);
    frames->done.store(true);
    consumer.join();
    std::printf("MEDIA_RESULT round=%d complete=%d output=%" PRIu64 " rendered=%" PRIu64 " acquired=%" PRIu64
        " position_us=%" PRId64 " dropped=%" PRIu64 " audio=%" PRIu64 " software_fallback=%d\n",
        round, completed, info.videoOutputFrames, info.videoRenderedFrames, frames->acquired, info.positionUs,
        info.videoDroppedFrames, info.audioOutputBuffers, info.softwareDecoderFallbackUsed);
    ReportDecoder(info.diagnostics);
    return completed && frames->acquired > 0;
}

bool ProbeFile(const char *path, bool synchronous, bool surface, int rounds)
{
    ProbeResources resources;
    resources.fd = open(path, O_RDONLY);
    struct stat input {};
    if (resources.fd < 0 || fstat(resources.fd, &input) != 0 || !S_ISREG(input.st_mode) || input.st_size <= 0) {
        std::puts("Open media fixture failed");
        return false;
    }
    resources.image = OH_ConsumerSurface_Create();
    auto *window = resources.image == nullptr ? nullptr : OH_NativeImage_AcquireNativeWindow(resources.image);
    if (window == nullptr) {
        std::puts("Create offscreen surface failed");
        return false;
    }
    auto *manager = NativeXComponentSample::PluginManager::GetInstance();
    manager->SetPluginWindow(window, WINDOW_WIDTH, WINDOW_HEIGHT);
    SampleInfo config;
    config.source.inputFd = resources.fd;
    config.source.inputFileSize = input.st_size;
    config.codec.codecSyncMode = synchronous ? 1 : 0;
    config.codec.codecRunMode = surface ? SURFACE : BUFFER;
    config.audioPlayback.volume = 0;
    bool completed = true;
    {
        // 超时停止也可能异步回调，完成状态必须比播放器活得更久。
        ProbeCompletion completion;
        Player player;
        for (int round = 1; round <= rounds && completed; ++round) {
            completed = ProbeRound(player, config, completion, resources.image, round);
        }
    }
    manager->SetPluginWindow(nullptr, 0, 0);
    return completed;
}
} // namespace

int main(int argc, char **argv)
{
    const bool replay = argc == REPLAY_ARGUMENTS && std::string_view(argv[4]) == "replay";
    if (argc != REQUIRED_ARGUMENTS && !replay) {
        std::puts("Usage: DevicePlaybackProbe <sample> <sync|async> <surface|buffer> [replay]");
        return 1;
    }
    const std::string_view syncMode(argv[2]);
    const std::string_view runMode(argv[3]);
    if ((syncMode != "sync" && syncMode != "async") || (runMode != "surface" && runMode != "buffer")) {
        return 1;
    }
    return ProbeFile(argv[1], syncMode == "sync", runMode == "surface", replay ? REPLAY_ROUNDS : 1) ? 0 : 1;
}
