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
#include "TestCheck.h"
#include <algorithm>
#include <array>
#include <atomic>
#include <cstddef>
#include <cstdlib>
#include <iostream>
#include <map>
#include <system_error>
#include <vector>
#include "sample/recorder/core/Recorder.h"

struct OH_AVBuffer {};
struct OH_AVFormat {};
struct OH_ImageNative {};

namespace {
constexpr int CREATE_FAILURE = -7;
constexpr int START_FAILURE = -11;
constexpr int RELEASE_FAILURE = -13;
constexpr int MUX_WRITE_FAILURE = -19;
constexpr int REPLAY_COUNT = 3;
constexpr int RELEASE_ATTEMPTS_AFTER_RETRY = 2;
constexpr int RELEASE_ATTEMPTS_AFTER_NEXT_SESSION = RELEASE_ATTEMPTS_AFTER_RETRY + 1;
constexpr int MUXER_CLEANUP = 1;
constexpr int ENCODER_CLEANUP = 2;
constexpr int DRAIN_DEADLINE_SECONDS = 5;
constexpr int DRAIN_UPPER_BOUND_MS = 6500;
constexpr int32_t FRAME_BYTES = 32;
constexpr int32_t SOURCE_CONFIG_BYTES = 30;
constexpr int32_t OUTPUT_CONFIG_BYTES = 29;
constexpr int32_t AUDIO_SAMPLE_RATE = 48'000;
constexpr int32_t AUDIO_CHANNEL_COUNT = 2;
constexpr int32_t AUDIO_SAMPLE_FRAME_BYTES = AUDIO_CHANNEL_COUNT * sizeof(int16_t);
constexpr int32_t AUDIO_INPUT_FRAMES = 960;
constexpr int32_t AUDIO_INPUT_BYTES = AUDIO_INPUT_FRAMES * AUDIO_SAMPLE_FRAME_BYTES;
constexpr size_t AAC_FRAME_BYTES = 1024 * AUDIO_SAMPLE_FRAME_BYTES;
constexpr size_t AUDIO_TAIL_BYTES = AAC_FRAME_BYTES + AUDIO_SAMPLE_FRAME_BYTES;
constexpr size_t PADDED_AUDIO_TAIL_BYTES = (AUDIO_TAIL_BYTES + AAC_FRAME_BYTES - 1) / AAC_FRAME_BYTES * AAC_FRAME_BYTES;
constexpr int64_t US_PER_SECOND = 1'000'000;
constexpr int64_t AUDIO_INPUT_POLL_US = 100'000;
constexpr uint8_t AUDIO_UNWRITTEN_BYTE = 0xAB;
constexpr size_t AUDIO_PCM_PATTERN_LENGTH = 251;
constexpr int32_t AUDIO_TRACK_ID = 1;
constexpr int64_t FRAME_PTS_US = 10000;
constexpr int64_t NS_PER_US = 1000;
constexpr int64_t TAIL_DELTA_US = 20000;
constexpr int32_t DUAL_OUTPUT_COUNT = 2;
constexpr uint32_t ORDINARY_VIDEO_FRAMES_PER_OUTPUT = 1;
constexpr uint32_t VIDEO_FRAMES_PER_OUTPUT_WITH_TAIL = ORDINARY_VIDEO_FRAMES_PER_OUTPUT + 1;
constexpr int32_t OUTPUT_POLL_MS = 20;
constexpr int32_t MOCK_SECONDARY_FD = 100;
constexpr int32_t INPUT_FAILURE = -17;
constexpr int32_t INPUT_WIDTH = 1280;
constexpr int32_t INPUT_HEIGHT = 720;
constexpr int64_t CAMERA_TIMESTAMP_NS = 1000000;
constexpr auto INPUT_TEST_TIMEOUT = std::chrono::seconds(2);
constexpr auto PENDING_REPORT_TIMEOUT = std::chrono::seconds(8);
constexpr auto BLOCKED_MUXER_TIMEOUT = std::chrono::seconds(10);
constexpr auto PENDING_REPORT_POLL_INTERVAL = std::chrono::milliseconds(10);

using TestSupport::Require;

struct Boundary {
    int create = 0;
    int start = 0;
    int notify = 0;
    int release = 0;
    int muxCloses = 0;
    int codecCloses = 0;
    bool eos = true;
    bool videoEosHasData = false;
    bool secondaryConfigChanges = false;
    bool timeout = false;
    bool writeFails = false;
    bool freeFails = false;
    bool inputAcquireFails = false;
    bool inputPushFails = false;
    bool bufferInput = false;
    CodecUserData *video = nullptr;
    std::vector<int> cleanup;
} g_boundary;

struct MuxerReleaseGate {
    std::mutex mutex;
    std::condition_variable condition;
    bool entered = false;
    bool resume = false;
};

MuxerReleaseGate *g_muxerReleaseGate = nullptr;
std::map<const VideoEncoder *, CodecUserData *> g_videoContexts;
std::atomic<int32_t> g_videoFrees {0};
std::atomic<int32_t> g_videoWrites {0};
std::atomic<int32_t> g_outputConfigWrites {0};
std::atomic<int32_t> g_tailWrites {0};
std::atomic<int32_t> g_eosFreeAttempts {0};
std::atomic<int32_t> g_inputEosAttempts {0};
std::atomic<int32_t> g_inputFrames {0};
std::mutex g_inputMutex;
std::condition_variable g_inputCond;
bool g_frameReady = false;
bool g_inputCancelled = false;
std::thread::id g_inputThread;
std::thread::id g_eosThread;
OH_AVBuffer g_inputBuffer;
std::vector<uint8_t> g_inputPixels;
bool g_snapshotPixels = false;
bool g_snapshotResult = false;
int32_t g_snapshotWidth = 0;
int32_t g_snapshotHeight = 0;
OH_AVBuffer g_tailBuffer;
OH_AVFormat g_inputFormat;
OH_ImageNative g_cameraImage;
OH_AVBuffer g_audioBuffer;
constexpr int32_t AUDIO_EOS_SAMPLE_BYTES = 16;
constexpr int32_t SNAPSHOT_CHROMA_SUBSAMPLING = 2;
constexpr int32_t SNAPSHOT_LUMA_RANGE = 251;
constexpr int32_t SNAPSHOT_CHROMA_BASE = 200;
constexpr int32_t SNAPSHOT_CHROMA_RANGE = 50;
constexpr int32_t SNAPSHOT_REQUEST_SETTLE_MS = 100;
constexpr int32_t SNAPSHOT_TIMEOUT_MS = 3000;
constexpr int32_t SNAPSHOT_FEED_INTERVAL_MS = 20;
constexpr int32_t SNAPSHOT_FEED_ATTEMPTS = 50;
constexpr int64_t AUDIO_EOS_PTS_US = 20'000;
bool g_audioEosHasSample = false;
int32_t g_audioEosWrites = 0;
int32_t g_audioEosReturns = 0;
std::array<uint8_t, AUDIO_INPUT_BYTES> g_audioStorage {};
CodecUserData *g_audioContext = nullptr;
AudioCapturer *g_retainedCapturer = nullptr;
int32_t g_captureReleaseResult = AUDIOSTREAM_SUCCESS;
bool g_audioInputSync = false;
std::atomic<bool> g_audioInputTryAgain {false};
struct AudioSubmission {
    int64_t ptsUs;
    std::vector<uint8_t> pcm;
};
std::vector<AudioSubmission> g_audioSubmissions;

void QueueAudioInput()
{
    auto input = std::make_shared<CodecBufferInfo>();
    input->buffer = &g_audioBuffer;
    g_audioContext->inputBufferQueue.Enqueue(input);
}

void QueueInputBuffer(CodecUserData *context)
{
    auto input = std::make_shared<CodecBufferInfo>();
    input->buffer = &g_inputBuffer;
    context->inputBufferQueue.Enqueue(input);
}

void ResetBufferInput()
{
    g_boundary = {};
    g_inputEosAttempts = 0;
    g_inputFrames = 0;
    g_eosFreeAttempts = 0;
    g_videoWrites = 0;
    g_videoFrees = 0;
    std::lock_guard<std::mutex> lock(g_inputMutex);
    g_frameReady = false;
    g_inputCancelled = false;
    g_inputThread = {};
    g_eosThread = {};
}

void WaitForInputFrame()
{
    std::unique_lock<std::mutex> lock(g_inputMutex);
    Require(g_inputCond.wait_for(lock, INPUT_TEST_TIMEOUT, []() { return g_inputFrames.load() == 1; }),
        "Camera frame reaches the production input worker");
}

// 在同步、异步模式下检查普通帧、无图像和暂停停止；EOS必须由输入线程提交。
void TestBufferInputStop(bool synchronous, bool paused, bool withFrame)
{
    ResetBufferInput();
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    info.video.bufferInput = true;
    info.codec.codecSyncMode = synchronous;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start Buffer input recording");
    if (withFrame) {
        {
            std::lock_guard<std::mutex> lock(g_inputMutex);
            g_frameReady = true;
        }
        g_inputCond.notify_all();
        WaitForInputFrame();
    }
    if (paused) {
        const int32_t ret = recorder.SetPaused(recorder.GetSessionReport().id, true);
        if (ret != 0) {
            const auto failure = recorder.GetFailure();
            std::cerr << "Pause failed: " << failure.stage << " " << failure.message << std::endl;
        }
        Require(ret == 0, "Pause Buffer input");
    }
    Require(recorder.StopStart() == 0 && recorder.StopEnd() == 0, "Input EOS drains before destruction");
    Require(g_inputEosAttempts == 1 && g_eosFreeAttempts == 0, "Submit EOS once and leave output EOS to Destroy");
    Require(g_eosThread != std::this_thread::get_id(), "The input worker submits EOS");
    Require(!withFrame || g_eosThread == g_inputThread, "Ordinary frames and EOS use the same input worker");
    Require(g_inputFrames == (withFrame ? 1 : 0) && g_videoWrites == g_inputFrames && g_videoFrees == g_inputFrames,
        "Ordinary video frames remain written and returned once");
    Require(!recorder.IsSessionActive(), "Buffer recording releases all workers");
}

// 抓拍取下一帧的紧凑NV12数据；没有新帧时在超时后返回，Surface输入直接拒绝。
// 亮度按行取模，色度行从固定基数开始递增，用来核对抓拍保留的Y和UV平面。
size_t FillSnapshotPixels()
{
    const size_t yBytes = static_cast<size_t>(INPUT_WIDTH) * INPUT_HEIGHT;
    g_inputPixels.assign(yBytes + yBytes / SNAPSHOT_CHROMA_SUBSAMPLING, 0);
    for (int32_t row = 0; row < INPUT_HEIGHT; ++row) {
        const size_t rowOffset = static_cast<size_t>(row) * INPUT_WIDTH;
        std::fill_n(g_inputPixels.begin() + rowOffset, INPUT_WIDTH, row % SNAPSHOT_LUMA_RANGE);
    }
    for (int32_t row = 0; row < INPUT_HEIGHT / SNAPSHOT_CHROMA_SUBSAMPLING; ++row) {
        std::fill_n(g_inputPixels.begin() + yBytes + static_cast<size_t>(row) * INPUT_WIDTH, INPUT_WIDTH,
            static_cast<uint8_t>(SNAPSHOT_CHROMA_BASE + row % SNAPSHOT_CHROMA_RANGE));
    }
    return yBytes;
}

void TestVideoSnapshot(bool synchronous, bool withFrame)
{
    ResetBufferInput();
    g_snapshotPixels = withFrame;
    g_snapshotWidth = 0;
    g_snapshotHeight = 0;
    const size_t yBytes = FillSnapshotPixels();
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    info.video.bufferInput = true;
    info.video.videoWidth = INPUT_WIDTH;
    info.video.videoHeight = INPUT_HEIGHT;
    info.codec.codecSyncMode = synchronous;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start recording for snapshot");
    std::vector<uint8_t> frame;
    std::atomic<bool> requestDone {false};
    std::thread request([&recorder, &frame, &requestDone]() {
        g_snapshotResult = recorder.RequestVideoSnapshot(frame, g_snapshotWidth, g_snapshotHeight, SNAPSHOT_TIMEOUT_MS);
        requestDone = true;
    });
    // 抓拍请求登记前到达的帧不会被取走；替身图像的时间戳不变，第二帧会被丢弃，因此先等请求线程登记。
    std::this_thread::sleep_for(std::chrono::milliseconds(SNAPSHOT_REQUEST_SETTLE_MS));
    for (int attempt = 0; attempt < SNAPSHOT_FEED_ATTEMPTS && !requestDone; ++attempt) {
        {
            std::lock_guard<std::mutex> lock(g_inputMutex);
            g_frameReady = true;
        }
        g_inputCond.notify_all();
        std::this_thread::sleep_for(std::chrono::milliseconds(SNAPSHOT_FEED_INTERVAL_MS));
    }
    request.join();

    Require(g_snapshotResult == withFrame, "Snapshot needs a Buffer input frame");
    Require(frame.size() == (withFrame ? yBytes + yBytes / SNAPSHOT_CHROMA_SUBSAMPLING : 0),
        "Snapshot removes stride padding");
    Require(g_snapshotWidth == (withFrame ? INPUT_WIDTH : 0) && g_snapshotHeight == (withFrame ? INPUT_HEIGHT : 0),
        "Snapshot reports the configured size");
    if (withFrame) {
        Require(frame[0] == 0 && frame[INPUT_WIDTH] == 1 && frame[yBytes] == SNAPSHOT_CHROMA_BASE &&
            frame[yBytes + INPUT_WIDTH] == SNAPSHOT_CHROMA_BASE + 1,
            "Snapshot keeps Y and UV planes");
    }
    Require(recorder.StopStart() == 0 && recorder.StopEnd() == 0, "Stop after snapshot");
    g_snapshotPixels = false;
    g_inputPixels.clear();
}

// EOS取Buffer或提交失败时停止录制，不重发EOS，也不继续等待输出排空。
void TestBufferInputEosFailure(bool synchronous, bool acquireFails)
{
    ResetBufferInput();
    g_boundary.inputAcquireFails = acquireFails;
    g_boundary.inputPushFails = !acquireFails;
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    info.video.bufferInput = true;
    info.codec.codecSyncMode = synchronous;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start Buffer EOS failure case");
    const int32_t expected = !synchronous && acquireFails ? AVCODEC_SAMPLE_ERR_ERROR : INPUT_FAILURE;
    Require(recorder.StopEnd() == expected, "EOS acquisition and submission failures reach the caller");
    Require(!recorder.IsSessionActive() && !recorder.GetFailure().stage.empty(), "EOS failure finishes cleanup");
    Require(g_inputEosAttempts == (acquireFails ? 0 : 1), "Failed EOS is not retried");
}

// codec错误直接结束输入，不走正常停止时的EOS提交分支。
void TestBufferInputAbort(bool synchronous)
{
    ResetBufferInput();
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    info.video.bufferInput = true;
    info.codec.codecSyncMode = synchronous;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start Buffer abort case");
    g_boundary.video->hasError.store(true);
    Require(recorder.StopEnd() != 0 && !recorder.IsSessionActive(), "Callback failure releases Buffer recording");
    Require(g_inputEosAttempts == 0, "Aborted input does not submit EOS");
}
void TestPartialInitializationAndRetry()
{
    g_boundary = {};
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    g_boundary.create = CREATE_FAILURE;
    Require(recorder.Init(info) == CREATE_FAILURE, "recorder.Init(info) == CREATE_FAILURE");
    Require(!recorder.IsSessionActive(), "!recorder.IsSessionActive()");
    Require(g_boundary.muxCloses == 1, "g_boundary.muxCloses == 1");
    Require(g_boundary.codecCloses == 1, "g_boundary.codecCloses == 1");
    g_boundary.create = 0;
    Require(recorder.Init(info) == 0, "recorder.Init(info) == 0");
    const int32_t stopped = recorder.StopEnd();
    if (stopped != 0) {
        const auto failure = recorder.GetFailure();
        std::cerr << "Initialized recorder stop: " << failure.stage << " code=" << failure.code << std::endl;
    }
    Require(stopped == 0, "Initialized recorder releases without a drain");
    Require(!recorder.IsSessionActive(), "!recorder.IsSessionActive()");
}
void TestStartFailure()
{
    g_boundary = {};
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    Require(recorder.Init(info) == 0, "recorder.Init(info) == 0");
    g_boundary.start = START_FAILURE;
    Require(recorder.Start() == START_FAILURE, "recorder.Start() == START_FAILURE");
    Require(!recorder.IsSessionActive(), "!recorder.IsSessionActive()");
    Require(g_boundary.cleanup == std::vector<int>({ MUXER_CLEANUP, ENCODER_CLEANUP }),
        "g_boundary.cleanup == std::vector<int>({MUXER_CLEANUP, ENCODER_CLEANUP})");
}
std::atomic<int> g_releaseThreadStarts {0};
bool g_failReleaseThreadCreation = false;

std::thread StartTestReleaseThread(std::function<void()> release)
{
    ++g_releaseThreadStarts;
    if (g_failReleaseThreadCreation) {
        throw std::system_error(std::make_error_code(std::errc::resource_unavailable_try_again));
    }
    return std::thread(std::move(release));
}

void TestReleaseThreadCreationFailure()
{
    g_boundary = {};
    g_releaseThreadStarts = 0;
    g_failReleaseThreadCreation = true;
    Recorder recorder(StartTestReleaseThread);
    SampleInfo info;
    info.audio.enabled = false;
    Require(recorder.Init(info) != 0 && !recorder.IsSessionActive(),
        "The recorder fails initialization before taking ownership of session resources");
    Require(recorder.GetFailure().stage == "recorder.release.thread" && g_boundary.cleanup.empty(),
        "Report the thread failure without releasing resources that were never opened");

    g_failReleaseThreadCreation = false;
    Require(recorder.Init(info) == 0, "Retry reserves a release thread");
    g_boundary.start = START_FAILURE;
    Require(recorder.Start() == START_FAILURE && !recorder.IsSessionActive(), "Startup reports its first error");
    const std::vector<int> expectedCleanup { MUXER_CLEANUP, ENCODER_CLEANUP };
    Require(g_releaseThreadStarts == RELEASE_ATTEMPTS_AFTER_RETRY && g_boundary.cleanup == expectedCleanup,
        "Startup rollback uses the reserved thread and destroys each resource once");

    g_boundary = {};
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Recording starts after a prior cleanup");
    Require(recorder.StopEnd() == 0 && !recorder.IsSessionActive(), "Normal stop uses the reserved thread");
    Require(g_releaseThreadStarts == RELEASE_ATTEMPTS_AFTER_NEXT_SESSION && g_boundary.cleanup == expectedCleanup,
        "Normal stop does not need another release thread");
}

void TestReleaseAfterCodecCallbackFailure()
{
    g_boundary = {};
    g_releaseThreadStarts = 0;
    g_failReleaseThreadCreation = false;
    MuxerReleaseGate gate;
    g_muxerReleaseGate = &gate;
    Recorder recorder(StartTestReleaseThread);
    SampleInfo info;
    info.audio.enabled = false;
    info.codec.codecSyncMode = true;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start recording before injecting a callback failure");
    g_boundary.video->hasError.store(true);
    {
        std::unique_lock<std::mutex> lock(gate.mutex);
        Require(gate.condition.wait_for(lock, INPUT_TEST_TIMEOUT, [&gate]() { return gate.entered; }),
            "A codec callback failure starts cleanup before StopEnd");
        gate.resume = true;
    }
    gate.condition.notify_all();
    Require(recorder.StopEnd() != 0 && !recorder.IsSessionActive(), "StopEnd observes the codec error after cleanup");
    g_muxerReleaseGate = nullptr;
    Require(g_releaseThreadStarts == 1 && recorder.GetFailure().stage == "recorder.output",
        "Abort reuses its release thread and keeps the codec failure");
    Require(g_boundary.cleanup == std::vector<int>({ MUXER_CLEANUP, ENCODER_CLEANUP }),
        "Callback failure destroys each resource once");
}

void TestCameraInputHeldOnFailure(bool startFailure)
{
    g_boundary = {};
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    info.codec.codecSyncMode = true;
    Require(recorder.Init(info) == 0, "Prepare the recorder");
    const auto id = recorder.GetSessionReport().id;
    Require(!recorder.BindCameraInput(id + "_stale"), "Reject another session ID");
    Require(recorder.BindCameraInput(id), "Bind the camera input before it starts producing frames");
    if (startFailure) {
        g_boundary.start = START_FAILURE;
        Require(recorder.Start() == START_FAILURE, "Report startup failure without waiting for camera stop");
    } else {
        Require(recorder.Start() == 0, "Start recording");
        g_boundary.video->hasError.store(true);
        const auto deadline = std::chrono::steady_clock::now() + INPUT_TEST_TIMEOUT;
        while (recorder.GetFailure().stage.empty() && std::chrono::steady_clock::now() < deadline) {
            std::this_thread::sleep_for(PENDING_REPORT_POLL_INTERVAL);
        }
        Require(recorder.GetFailure().stage == "recorder.output", "Report the encoding failure to the page");
    }
    Require(recorder.IsSessionActive(), "Keep the session while the camera owns its input");
    Require(recorder.StopEnd() != 0 && !recorder.IsSessionActive(), "Complete release upon confirmed camera stop");
    Require(g_boundary.cleanup == std::vector<int>({ MUXER_CLEANUP, ENCODER_CLEANUP }),
        "The muxer and encoder are released exactly once");
}

void TestStopAndImmediateReplay(bool synchronous, bool dual)
{
    g_boundary = {};
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    info.codec.codecSyncMode = synchronous;
    info.output.enableDualOutput = dual;
    info.output.secondaryOutputFd = MOCK_SECONDARY_FD;
    g_videoFrees = 0;
    g_videoWrites = 0;
    g_eosFreeAttempts = 0;
    for (int session = 0; session < REPLAY_COUNT; ++session) {
        Require(recorder.Init(info) == 0, "recorder.Init(info) == 0");
        const auto ready = recorder.GetCleanupProgress();
        Require(ready.stage == "idle" && !ready.active && ready.revision == 0, "New session resets cleanup progress");
        Require(ready.elapsedMs == 0 && ready.totalMs == 0, "New session starts with no cleanup time");
        Require(recorder.Start() == 0, "recorder.Start() == 0");
        Require(recorder.StopStart() == 0, "recorder.StopStart() == 0");
        const int32_t stopped = recorder.StopEnd();
        if (stopped != 0) {
            const auto failure = recorder.GetFailure();
            std::cerr << "Running recorder stop: " << failure.stage << " code=" << failure.code << std::endl;
        }
        Require(stopped == 0, "Running recorder drains before release");
        Require(!recorder.IsSessionActive(), "!recorder.IsSessionActive()");
        const auto completed = recorder.GetCleanupProgress();
        Require(completed.stage == "output.finalize" && !completed.active && completed.revision > 0,
            "Stopping retains the final cleanup stage until the next session");
    }
    const int32_t streamSessions = REPLAY_COUNT * (dual ? 2 : 1);
    Require(g_boundary.muxCloses == streamSessions && g_boundary.codecCloses == streamSessions,
        "Every primary and secondary codec is destroyed after its output thread ends");
    Require(g_videoFrees == streamSessions && g_videoWrites == streamSessions && g_eosFreeAttempts == 0,
        "Ordinary frames are written and returned once; EOS ends each worker without Free");
}

void TestVideoEosPayload(bool synchronous)
{
    g_boundary = {};
    g_boundary.videoEosHasData = true;
    g_videoFrees = 0;
    g_videoWrites = 0;
    g_tailWrites = 0;
    g_eosFreeAttempts = 0;
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    info.codec.codecSyncMode = synchronous;
    info.output.enableDualOutput = true;
    info.output.secondaryOutputFd = MOCK_SECONDARY_FD;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start both recording outputs");
    Require(recorder.StopEnd() == 0, "Stop drains both payload-bearing EOS outputs");
    Require(g_tailWrites == DUAL_OUTPUT_COUNT &&
        g_videoWrites == DUAL_OUTPUT_COUNT * VIDEO_FRAMES_PER_OUTPUT_WITH_TAIL,
        "Each muxer writes its regular frame and its EOS payload");
    Require(recorder.GetOutputStats(true).frames == VIDEO_FRAMES_PER_OUTPUT_WITH_TAIL &&
        recorder.GetOutputStats(false).frames == VIDEO_FRAMES_PER_OUTPUT_WITH_TAIL,
        "Both output frame counts include the recorded tail");
    Require(g_videoFrees == DUAL_OUTPUT_COUNT * ORDINARY_VIDEO_FRAMES_PER_OUTPUT && g_eosFreeAttempts == 0 &&
        g_boundary.codecCloses == DUAL_OUTPUT_COUNT, "Both EOS indices are reclaimed by codec destruction");
}

void TestSecondaryOutputConfiguration()
{
    g_boundary = {};
    g_boundary.secondaryConfigChanges = true;
    g_videoFrees = 0;
    g_videoWrites = 0;
    g_outputConfigWrites = 0;
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    info.codec.codecSyncMode = false;
    info.output.enableDualOutput = true;
    info.output.secondaryOutputFd = MOCK_SECONDARY_FD;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start both recording outputs");
    Require(recorder.StopEnd() == 0, "Close both streams with the selected configuration");
    Require(g_outputConfigWrites == 1 && g_videoWrites == DUAL_OUTPUT_COUNT,
        "Write only the final secondary configuration, before the first sample");
    constexpr int buffersPerOutput = 2;
    Require(g_videoFrees == DUAL_OUTPUT_COUNT * buffersPerOutput,
        "Return both configuration indices and ordinary frames");
}

bool WaitForPendingRelease(const Recorder &recorder)
{
    const auto deadline = std::chrono::steady_clock::now() + PENDING_REPORT_TIMEOUT;
    do {
        const auto report = recorder.GetSessionReport();
        if (std::any_of(report.timeline.begin(), report.timeline.end(), [](const SessionTimelineEvent &event) {
            return event.stage == "release.pending";
        })) {
            return true;
        }
        std::this_thread::sleep_for(PENDING_REPORT_POLL_INTERVAL);
    } while (std::chrono::steady_clock::now() < deadline);
    return false;
}

void TestCleanupProgressDuringMuxerRelease()
{
    g_boundary = {};
    g_boundary.release = RELEASE_FAILURE;
    MuxerReleaseGate gate;
    g_muxerReleaseGate = &gate;
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start recording before blocking muxer release");
    int32_t stopResult = AVCODEC_SAMPLE_ERR_OK;
    std::thread stopThread([recorderPtr = &recorder, result = &stopResult]() {
        *result = recorderPtr->StopEnd();
    });
    {
        std::unique_lock<std::mutex> lock(gate.mutex);
        Require(gate.condition.wait_for(lock, INPUT_TEST_TIMEOUT, [gatePtr = &gate]() { return gatePtr->entered; }),
            "Stop reaches muxer release");
    }
    const auto pending = recorder.GetCleanupProgress();
    Require(pending.stage == "muxers.release" && pending.active && pending.revision > 0,
        "Read cleanup progress while muxer release holds the session lock");
    Require(pending.elapsedMs >= 0 && pending.totalMs >= pending.elapsedMs, "Cleanup timings use the same clock");
    const bool pendingReported = WaitForPendingRelease(recorder);
    {
        std::lock_guard<std::mutex> lock(gate.mutex);
        gate.resume = true;
    }
    gate.condition.notify_all();
    stopThread.join();
    g_muxerReleaseGate = nullptr;
    Require(pendingReported, "Report a pending release while muxer release holds the session lock");
    Require(stopResult == RELEASE_FAILURE, "Cleanup progress preserves the muxer release error");
    const auto completed = recorder.GetCleanupProgress();
    Require(completed.stage == "output.finalize" && !completed.active && completed.revision > pending.revision,
        "Cleanup progress advances after releasing the muxer");
    Require(completed.totalMs >= pending.totalMs, "Completed cleanup retains the total duration");
}

void TestVideoOutputFailure(bool writeFails, bool freeFails)
{
    g_boundary = {};
    g_boundary.freeFails = freeFails;
    g_boundary.writeFails = writeFails;
    g_videoFrees = 0;
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = false;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start recording for output failure");
    Require(recorder.StopEnd() != 0 && !recorder.IsSessionActive(), "An output failure still releases the session");
    Require(g_videoFrees == ORDINARY_VIDEO_FRAMES_PER_OUTPUT, "Return the ordinary output index once on failure");
    const auto failure = recorder.GetFailure();
    Require(failure.stage == (writeFails ? "recorder.primary.mux.write" : "recorder.video.release") &&
        failure.code == (writeFails ? MUX_WRITE_FAILURE : RELEASE_FAILURE), "Keep the first output error");
}
void TestMissingEosAndReleaseFailure()
{
    for (bool eos : { false, true }) {
        g_boundary = {};
        g_boundary.eos = eos;
        g_boundary.release = eos ? RELEASE_FAILURE : 0;
        Recorder recorder;
        SampleInfo info;
        info.audio.enabled = false;
        Require(recorder.Init(info) == 0, "recorder.Init(info) == 0");
        Require(recorder.Start() == 0, "recorder.Start() == 0");
        Require(recorder.StopEnd() != 0, "recorder.StopEnd() != 0");
        Require(!recorder.GetFailure().stage.empty(), "!recorder.GetFailure().stage.empty()");
        Require(!recorder.IsSessionActive(), "!recorder.IsSessionActive()");
    }
}
void TestSharedDrainDeadline()
{
    g_boundary = {};
    g_boundary.timeout = true;
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = true;
    info.audio.audioChannelCount = AUDIO_CHANNEL_COUNT;
    info.audio.audioSampleRate = AUDIO_SAMPLE_RATE;
    info.audio.audioMaxInputSize = AUDIO_INPUT_BYTES;
    Require(recorder.Init(info) == 0, "recorder.Init(info) == 0");
    Require(recorder.Start() == 0, "recorder.Start() == 0");
    const auto started = std::chrono::steady_clock::now();
    Require(recorder.StopEnd() != 0, "recorder.StopEnd() != 0");
    const auto elapsed = std::chrono::steady_clock::now() - started;
    Require(elapsed >= std::chrono::seconds(DRAIN_DEADLINE_SECONDS),
        "elapsed >= std::chrono::seconds(DRAIN_DEADLINE_SECONDS)");
    Require(elapsed < std::chrono::milliseconds(DRAIN_UPPER_BOUND_MS),
        "elapsed < std::chrono::milliseconds(DRAIN_UPPER_BOUND_MS)");
    Require(!recorder.IsSessionActive(), "!recorder.IsSessionActive()");
}
}

// 编码器、封装器和相机由宿主替换，录制会话和收尾链接生产实现。
extern "C" {
int OH_LOG_Print(LogType, LogLevel, unsigned int, const char *, const char *, ...)
{
    return 0;
}
OH_AVFormat *FakeAvFormatCreate() __asm__("OH_AVFormat_Create");
OH_AVFormat *FakeAvFormatCreate()
{
    return nullptr;
}
void FakeAvFormatDestroy(OH_AVFormat *) __asm__("OH_AVFormat_Destroy");
void FakeAvFormatDestroy(OH_AVFormat *)
{
}
uint8_t *FakeAvBufferGetAddr(OH_AVBuffer *) __asm__("OH_AVBuffer_GetAddr");
uint8_t *FakeAvBufferGetAddr(OH_AVBuffer *buffer)
{
    if (buffer == &g_audioBuffer) { return g_audioStorage.data(); }
    return g_snapshotPixels ? g_inputPixels.data() : nullptr;
}
int32_t FakeAvBufferGetCapacity(OH_AVBuffer *) __asm__("OH_AVBuffer_GetCapacity");
int32_t FakeAvBufferGetCapacity(OH_AVBuffer *buffer)
{
    return buffer == &g_audioBuffer ? AUDIO_INPUT_BYTES :
        (g_snapshotPixels ? static_cast<int32_t>(g_inputPixels.size()) : FRAME_BYTES);
}
bool FakeAvFormatGetIntValue(OH_AVFormat *format, const char *key, int32_t *value)
    __asm__("OH_AVFormat_GetIntValue");
bool FakeAvFormatGetIntValue(OH_AVFormat *format, const char *key, int32_t *value)
{
    if (format != &g_inputFormat) {
        return false;
    }
    if (key == OH_MD_KEY_VIDEO_STRIDE) {
        *value = INPUT_WIDTH;
    } else if (key == OH_MD_KEY_VIDEO_SLICE_HEIGHT) {
        *value = INPUT_HEIGHT;
    } else if (key == OH_MD_KEY_PIXEL_FORMAT) {
        *value = AV_PIXEL_FORMAT_NV12;
    } else {
        return false;
    }
    return true;
}
bool FakeAvFormatGetLongValue(OH_AVFormat *, const char *, int64_t *) __asm__("OH_AVFormat_GetLongValue");
bool FakeAvFormatGetLongValue(OH_AVFormat *, const char *, int64_t *)
{
    return false;
}
bool FakeAvFormatGetDoubleValue(OH_AVFormat *, const char *, double *) __asm__("OH_AVFormat_GetDoubleValue");
bool FakeAvFormatGetDoubleValue(OH_AVFormat *, const char *, double *)
{
    return false;
}
void OH_NativeWindow_DestroyNativeWindow(OHNativeWindow *) { }
Image_ErrorCode OH_ImageNative_Release(OH_ImageNative *)
{
    return IMAGE_SUCCESS;
}
Image_ErrorCode OH_ImageNative_GetTimestamp(OH_ImageNative *, int64_t *timestamp)
{
    *timestamp = CAMERA_TIMESTAMP_NS;
    return IMAGE_SUCCESS;
}
}
const char *OH_MD_KEY_WIDTH = "width";
const char *OH_MD_KEY_HEIGHT = "height";
const char *OH_MD_KEY_FRAME_RATE = "fps";
const char *OH_MD_KEY_BITRATE = "bitrate";
const char *OH_MD_KEY_VIDEO_STRIDE = "stride";
const char *OH_MD_KEY_VIDEO_SLICE_HEIGHT = "sliceHeight";
const char *OH_MD_KEY_PIXEL_FORMAT = "pixelFormat";
const char *OH_AVCODEC_MIMETYPE_AUDIO_AAC = "audio/mp4a-latm";
Muxer::~Muxer() = default;
int32_t Muxer::Create(int32_t, int32_t)
{
    return g_boundary.create;
}
int32_t Muxer::Config(SampleInfo &)
{
    return 0;
}
int32_t Muxer::Start()
{
    return 0;
}
int32_t Muxer::GetVideoTrackId()
{
    return 0;
}
int32_t Muxer::GetAudioTrackId()
{
    return AUDIO_TRACK_ID;
}
int32_t Muxer::WriteSample(int32_t track, OH_AVBuffer *buffer, OH_AVCodecBufferAttr &attr)
{
    Require((attr.flags & AVCODEC_BUFFER_FLAGS_EOS) == 0, "Muxer receives media attributes without the EOS marker");
    if (track == AUDIO_TRACK_ID) {
        Require(attr.size == AUDIO_EOS_SAMPLE_BYTES && attr.pts == AUDIO_EOS_PTS_US &&
            buffer == &g_audioBuffer, "Preserve the audio tail sample attributes");
        ++g_audioEosWrites;
        return AVCODEC_SAMPLE_ERR_OK;
    }
    if (g_boundary.secondaryConfigChanges && attr.flags == AVCODEC_BUFFER_FLAGS_CODEC_DATA) {
        Require(attr.size == OUTPUT_CONFIG_BYTES && attr.pts == 0, "Write the output configuration at zero PTS");
        ++g_outputConfigWrites;
        return AVCODEC_SAMPLE_ERR_OK;
    }
    if (buffer == &g_tailBuffer) {
        Require(attr.size == FRAME_BYTES && attr.pts == TAIL_DELTA_US,
            "EOS payload preserves its size and rebases its timestamp");
        ++g_tailWrites;
    }
    ++g_videoWrites;
    return g_boundary.writeFails ? MUX_WRITE_FAILURE : AVCODEC_SAMPLE_ERR_OK;
}
int32_t Muxer::Release()
{
    if (auto *gate = g_muxerReleaseGate; gate != nullptr) {
        std::unique_lock<std::mutex> lock(gate->mutex);
        gate->entered = true;
        gate->condition.notify_all();
        Require(gate->condition.wait_for(lock, BLOCKED_MUXER_TIMEOUT, [gate]() { return gate->resume; }),
            "Host test releases the muxer gate");
    }
    g_boundary.cleanup.push_back(MUXER_CLEANUP);
    ++g_boundary.muxCloses;
    return g_boundary.release;
}
VideoEncoder::~VideoEncoder() = default;
int32_t VideoEncoder::Create(const std::string &)
{
    return 0;
}
int32_t VideoEncoder::CreateByName(const std::string &)
{
    return 0;
}
int32_t VideoEncoder::CreatePrimaryWithPreproc(const std::string &)
{
    return 0;
}
int32_t VideoEncoder::CreateSecondaryFromPrimary(VideoEncoder &)
{
    return 0;
}
int32_t VideoEncoder::Config(SampleInfo &info, CodecUserData *context, bool)
{
    g_boundary.video = context;
    g_videoContexts[this] = context;
    g_boundary.bufferInput = info.video.bufferInput;
    context->inputWidthStride = INPUT_WIDTH;
    context->inputHeightStride = INPUT_HEIGHT;
    context->isEncFirstFrame = info.codec.codecSyncMode;
    return 0;
}
int32_t VideoEncoder::Start()
{
    if (g_boundary.bufferInput && !g_boundary.inputAcquireFails) {
        QueueInputBuffer(g_videoContexts.at(this));
    }
    return g_boundary.start;
}
int32_t VideoEncoder::GetInputBuffer(CodecBufferInfo &info, int64_t)
{
    info.buffer = &g_inputBuffer;
    return g_boundary.inputAcquireFails ? INPUT_FAILURE : AVCODEC_SAMPLE_ERR_OK;
}
OH_AVFormat *VideoEncoder::GetInputDescription()
{
    return &g_inputFormat;
}
int32_t VideoEncoder::PushInputBuffer(CodecBufferInfo &info)
{
    const bool eos = (info.attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;
    {
        std::lock_guard<std::mutex> lock(g_inputMutex);
        if (eos) {
            ++g_inputEosAttempts;
            g_eosThread = std::this_thread::get_id();
            Require(info.attr.size == 0 && info.attr.offset == 0, "EOS input is empty");
        } else {
            ++g_inputFrames;
            g_inputThread = std::this_thread::get_id();
            Require(info.attr.size == FRAME_BYTES, "Camera image bytes reach the encoder");
        }
    }
    g_inputCond.notify_all();
    if (g_boundary.inputPushFails) {
        return INPUT_FAILURE;
    }
    g_videoContexts.at(this)->outputBufferQueue.Enqueue(std::make_shared<CodecBufferInfo>(info));
    if (!eos) {
        QueueInputBuffer(g_videoContexts.at(this));
    }
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t VideoEncoder::NotifyEndOfStream()
{
    auto *context = g_videoContexts.at(this);
    if (g_boundary.timeout) {
        return g_boundary.notify;
    }
    if (!g_boundary.eos) {
        context->hasError = true;
        context->outputBufferQueue.CancelWait();
        return g_boundary.notify;
    }
    if (g_boundary.secondaryConfigChanges && context == g_boundary.video) {
        for (const int32_t bytes : {SOURCE_CONFIG_BYTES, OUTPUT_CONFIG_BYTES}) {
            auto config = std::make_shared<CodecBufferInfo>();
            config->attr.flags = AVCODEC_BUFFER_FLAGS_CODEC_DATA;
            config->attr.size = bytes;
            context->outputBufferQueue.Enqueue(config);
        }
    }
    auto frame = std::make_shared<CodecBufferInfo>();
    frame->attr.size = FRAME_BYTES;
    frame->attr.pts = FRAME_PTS_US * NS_PER_US;
    context->outputBufferQueue.Enqueue(frame);
    auto output = std::make_shared<CodecBufferInfo>();
    output->attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    if (g_boundary.videoEosHasData) {
        output->buffer = &g_tailBuffer;
        output->attr.size = FRAME_BYTES;
        output->attr.pts = (FRAME_PTS_US + TAIL_DELTA_US) * NS_PER_US;
    }
    context->outputBufferQueue.Enqueue(output);
    return g_boundary.notify;
}
int32_t VideoEncoder::GetOutputBuffer(CodecBufferInfo &info, int64_t)
{
    const auto output = g_videoContexts.at(this)->outputBufferQueue.Dequeue(OUTPUT_POLL_MS);
    if (output == nullptr) {
        return AVCODEC_SAMPLE_ERR_AGAIN;
    }
    info = *output;
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t VideoEncoder::FreeOutputBuffer(const CodecBufferInfo &info)
{
    if (info.attr.flags & AVCODEC_BUFFER_FLAGS_EOS) {
        ++g_eosFreeAttempts;
        return AVCODEC_SAMPLE_ERR_ERROR;
    }
    ++g_videoFrees;
    return g_boundary.freeFails ? RELEASE_FAILURE : AVCODEC_SAMPLE_ERR_OK;
}
OH_AVFormat *VideoEncoder::GetOutputDescription()
{
    return nullptr;
}
int32_t VideoEncoder::Release()
{
    g_videoContexts.erase(this);
    g_boundary.cleanup.push_back(ENCODER_CLEANUP);
    ++g_boundary.codecCloses;
    return 0;
}
AudioEncoder::~AudioEncoder() = default;
int32_t AudioEncoder::Create(const std::string &)
{
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t AudioEncoder::Config(const SampleInfo &info, CodecUserData *context)
{
    g_audioContext = context;
    g_audioInputSync = info.codec.codecSyncMode;
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t AudioEncoder::Start()
{
    if (!g_audioInputSync) {
        QueueAudioInput();
    }
    return 0;
}
int32_t AudioEncoder::GetInputBuffer(CodecBufferInfo &info, int64_t timeoutUs)
{
    Require(g_audioInputSync, "Asynchronous mode only acquires audio input through the callback queue");
    Require(timeoutUs > 0 && timeoutUs <= AUDIO_INPUT_POLL_US, "Synchronous drain bounds each input query");
    if (g_audioInputTryAgain.exchange(false)) {
        return AVCODEC_SAMPLE_ERR_AGAIN;
    }
    info.buffer = &g_audioBuffer;
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t AudioEncoder::GetOutputBuffer(CodecBufferInfo &info, int64_t)
{
    auto output = g_audioContext->outputBufferQueue.Dequeue(OUTPUT_POLL_MS);
    if (output == nullptr) {
        return AVCODEC_SAMPLE_ERR_AGAIN;
    }
    info = *output;
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t AudioEncoder::PushInputBuffer(CodecBufferInfo &info)
{
    Require(info.attr.size > 0 && info.attr.size <= AUDIO_INPUT_BYTES,
        "PCM input fits the existing 20 ms encoder buffer");
    const std::vector<uint8_t> pcm(g_audioStorage.begin(), g_audioStorage.begin() + info.attr.size);
    g_audioSubmissions.push_back({info.attr.pts, pcm});
    g_audioStorage.fill(AUDIO_UNWRITTEN_BYTE);
    if (!g_audioInputSync) {
        QueueAudioInput();
    }
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t AudioEncoder::NotifyEndOfStream(CodecBufferInfo &)
{
    g_audioSubmissions.push_back({0, {}});
    auto output = std::make_shared<CodecBufferInfo>();
    output->attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
    if (g_audioEosHasSample) {
        output->attr.size = AUDIO_EOS_SAMPLE_BYTES;
        output->attr.pts = AUDIO_EOS_PTS_US;
        output->buffer = &g_audioBuffer;
    }
    g_audioContext->outputBufferQueue.Enqueue(output);
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t AudioEncoder::FreeOutputBuffer(const CodecBufferInfo &info)
{
    if ((info.attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0) {
        ++g_audioEosReturns;
    }
    return AVCODEC_SAMPLE_ERR_OK;
}
int32_t AudioEncoder::Release()
{
    return 0;
}
AudioCapturer::~AudioCapturer() = default;
bool AudioCapturer::AudioCapturerStart()
{
    return true;
}
int32_t AudioCapturer::AudioCapturerRelease()
{
    if (g_captureReleaseResult != AUDIOSTREAM_SUCCESS) {
        g_retainedCapturer = this;
    }
    return g_captureReleaseResult;
}
RecorderFrameReceiver::~RecorderFrameReceiver() = default;
bool RecorderFrameReceiver::Create(int32_t, int32_t)
{
    return true;
}
OH_ImageNative *RecorderFrameReceiver::ReadLatest(int32_t timeoutMs)
{
    std::unique_lock<std::mutex> lock(g_inputMutex);
    g_inputCond.wait_for(lock, std::chrono::milliseconds(timeoutMs), []() {
        return g_frameReady || g_inputCancelled;
    });
    if (g_frameReady) {
        g_frameReady = false;
        return &g_cameraImage;
    }
    return nullptr;
}
void RecorderFrameReceiver::CancelWait()
{
    {
        std::lock_guard<std::mutex> lock(g_inputMutex);
        g_inputCancelled = true;
    }
    g_inputCond.notify_all();
    if (g_boundary.inputAcquireFails && g_boundary.video != nullptr) {
        g_boundary.video->inputBufferQueue.CancelWait();
    }
}
bool RecorderFrameReceiver::Copy(OH_ImageNative *, OH_AVBuffer *, int32_t, int32_t, int32_t &size) const
{
    size = FRAME_BYTES;
    return true;
}
int32_t AudioCapturer::AudioCapturerInit(const SampleInfo &info, CodecUserData *context)
{
    context->captureQueue = PcmQueue(info.audio.audioMaxInputSize, AUDIO_TAIL_BYTES);
    return 0;
}
namespace {

void TestCaptureReleaseUnconfirmed()
{
    g_boundary = {};
    g_captureReleaseResult = AUDIOSTREAM_ERROR_ILLEGAL_STATE;
    {
        Recorder recorder;
        SampleInfo info;
        info.audio.enabled = true;
        Require(recorder.Init(info) == 0, "Prepare audio and video recording");
        Require(recorder.StopEnd() == AUDIOSTREAM_ERROR_ILLEGAL_STATE, "Propagate the capture release error");
        Require(recorder.IsSessionActive() && recorder.GetFailure().stage == "recorder.audio.capture.release",
            "Unconfirmed capture release retains the session");
        const auto timeline = recorder.GetSessionReport().timeline;
        const auto isReleased = [](const SessionTimelineEvent &event) {
            return event.stage == "native.released";
        };
        Require(std::none_of(timeline.begin(), timeline.end(), isReleased),
            "An unconfirmed release does not authorize ArkTS to close the session");
        Require(recorder.Init(info) != 0, "Retained capture blocks new recording");
    }
    Require(g_retainedCapturer != nullptr && g_audioContext != nullptr && g_audioContext->isDestroyed.load(),
        "Retained callback context stays valid and inactive after the recorder is destroyed");
    // 替身没有系统回调，断言结束后回收保留对象。
    delete g_retainedCapturer;
    delete g_audioContext;
    g_retainedCapturer = nullptr;
    g_audioContext = nullptr;
    g_captureReleaseResult = AUDIOSTREAM_SUCCESS;
}
void CheckAudioDrain(const std::vector<uint8_t> &captured, size_t expectedBytes)
{
    Require(!g_audioSubmissions.empty() && g_audioSubmissions.back().pcm.empty(), "Empty EOS is submitted last");
    std::vector<uint8_t> submitted;
    for (auto it = g_audioSubmissions.begin(); it != g_audioSubmissions.end() - 1; ++it) {
        Require(!it->pcm.empty(), "Empty EOS is submitted once");
        const auto frames = static_cast<int64_t>(submitted.size() / AUDIO_SAMPLE_FRAME_BYTES);
        Require(it->ptsUs == frames * US_PER_SECOND / AUDIO_SAMPLE_RATE, "PCM input has a continuous timeline");
        submitted.insert(submitted.end(), it->pcm.begin(), it->pcm.end());
    }
    Require(submitted.size() == expectedBytes && submitted.size() >= captured.size(),
        "Submitted PCM covers the captured samples and aligns to an AAC frame");
    Require(std::equal(captured.begin(), captured.end(), submitted.begin()), "Captured PCM bytes retain their order");
    Require(std::all_of(submitted.begin() + static_cast<std::ptrdiff_t>(captured.size()), submitted.end(),
        [](uint8_t byte) { return byte == 0; }), "Only silence follows the captured samples");
}

void TestStopDrainsCapturedAudio(bool synchronous, size_t bytes, size_t expectedBytes, bool dual = false)
{
    g_boundary = {};
    g_audioSubmissions.clear();
    g_audioEosWrites = 0;
    g_audioEosReturns = 0;
    g_audioStorage.fill(AUDIO_UNWRITTEN_BYTE);
    g_audioInputTryAgain.store(synchronous && bytes == AUDIO_SAMPLE_FRAME_BYTES);
    Recorder recorder;
    SampleInfo info;
    info.audio.enabled = true;
    info.audio.audioCodecMime = OH_AVCODEC_MIMETYPE_AUDIO_AAC;
    info.audio.audioChannelCount = AUDIO_CHANNEL_COUNT;
    info.audio.audioSampleRate = AUDIO_SAMPLE_RATE;
    info.audio.audioMaxInputSize = AUDIO_INPUT_BYTES;
    info.codec.codecSyncMode = synchronous;
    info.output.enableDualOutput = dual;
    info.output.secondaryOutputFd = dual ? MOCK_SECONDARY_FD : -1;
    Require(recorder.Init(info) == 0 && recorder.Start() == 0, "Start recording with an audio encoder");
    std::vector<uint8_t> pcm(bytes);
    for (size_t index = 0; index < pcm.size(); ++index) {
        pcm[index] = static_cast<uint8_t>(index % AUDIO_PCM_PATTERN_LENGTH + 1);
    }
    if (!pcm.empty()) {
        std::lock_guard<std::mutex> lock(g_audioContext->inputMutex);
        const bool written = g_audioContext->WriteCache(pcm.data(), static_cast<int32_t>(bytes));
        Require(written, "Supply capture data before normal stop");
    }
    Require(recorder.StopEnd() == 0, "Drain audio before normal release");
    CheckAudioDrain(pcm, expectedBytes);
    Require(g_audioEosWrites == (g_audioEosHasSample ? (dual ? DUAL_OUTPUT_COUNT : 1) : 0),
        "Mux each effective audio EOS sample once per output");
    Require(g_audioEosReturns == 1, "Return the single EOS buffer once");
}
} // namespace

int main()
{
    TestSecondaryOutputConfiguration();
    TestPartialInitializationAndRetry();
    TestStartFailure();
    TestReleaseThreadCreationFailure();
    TestReleaseAfterCodecCallbackFailure();
    TestCameraInputHeldOnFailure(true);
    TestCameraInputHeldOnFailure(false);
    for (bool synchronous : {false, true}) {
        for (bool dual : {false, true}) {
            TestStopAndImmediateReplay(synchronous, dual);
        }
        TestVideoEosPayload(synchronous);
        TestStopDrainsCapturedAudio(synchronous, 0, 0);
        TestStopDrainsCapturedAudio(synchronous, AUDIO_SAMPLE_FRAME_BYTES, AAC_FRAME_BYTES);
        TestStopDrainsCapturedAudio(synchronous, AUDIO_TAIL_BYTES, PADDED_AUDIO_TAIL_BYTES);
        TestStopDrainsCapturedAudio(synchronous, AAC_FRAME_BYTES, AAC_FRAME_BYTES);
        g_audioEosHasSample = true;
        TestStopDrainsCapturedAudio(synchronous, AUDIO_TAIL_BYTES, PADDED_AUDIO_TAIL_BYTES);
        TestStopDrainsCapturedAudio(synchronous, AUDIO_TAIL_BYTES, PADDED_AUDIO_TAIL_BYTES, true);
        g_audioEosHasSample = false;
    }
    TestVideoOutputFailure(true, false);
    TestVideoOutputFailure(false, true);
    TestVideoOutputFailure(true, true);
    TestCleanupProgressDuringMuxerRelease();
    TestMissingEosAndReleaseFailure();
    TestSharedDrainDeadline();
    TestCaptureReleaseUnconfirmed();
    for (bool synchronous : {false, true}) {
        TestBufferInputStop(synchronous, false, true);
        TestBufferInputStop(synchronous, true, true);
        TestBufferInputStop(synchronous, false, false);
        TestBufferInputStop(synchronous, true, false);
        TestBufferInputEosFailure(synchronous, false);
        TestBufferInputEosFailure(synchronous, true);
        TestBufferInputAbort(synchronous);
        TestVideoSnapshot(synchronous, true);
        TestVideoSnapshot(synchronous, false);
    }
    std::cout << "Recorder production lifecycle integration passed" << std::endl;
}
