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

#ifndef AVCODEC_TRANSCODE_JOB_H
#define AVCODEC_TRANSCODE_JOB_H

#include <atomic>
#include <chrono>
#include <memory>
#include <mutex>
#include <string>
#include <multimedia/player_framework/native_avcodec_videodecoder.h>
#include <multimedia/player_framework/native_avcodec_videoencoder.h>
#include <multimedia/player_framework/native_avcapability.h>
#include <multimedia/player_framework/native_avdemuxer.h>
#include <multimedia/player_framework/native_avmuxer.h>
#include <multimedia/player_framework/native_avsource.h>
#include "../process/video/TranscodeFrameProcessor.h"
#include "../../../common/NativeHandle.h"
#include "../../../common/OperationFailure.h"
#include "../diagnostics/TranscodeDiagnostics.h"
#include "../process/audio/TranscodeAudioPipeline.h"
#include "../codec/TranscodeCodecCallbacks.h"
#include "../process/video/gpu/TranscodeGpuProcessor.h"

struct TranscodeOptions {
    int32_t inputFd = -1;
    int32_t outputFd = -1;
    std::string mime = "video/avc";
    int64_t bitrate = 8000000;
    int32_t longEdge = 0;
    bool surface = false;
    bool gpu = false;
    bool grayscale = false;
    int32_t rotation = 0;
    std::vector<uint8_t> watermarkRgba;
    int32_t watermarkWidth = 0;
    int32_t watermarkHeight = 0;
    int32_t resizeMode = 0;
    int32_t encoderCategory = 0;
    int32_t audioMode = 0;
    int32_t audioTrack = 0;
    int32_t audioGainDb = 0;
    int64_t startTimeMs = 0;
    int64_t endTimeMs = 0;
    bool inspectOnly = false;
    bool previewOnly = false;
    int32_t previewTimeMs = 0;
    bool remuxOnly = false;
    int32_t codecMode = 0;
    int32_t scalingFilter = 0;
    int32_t frameRateLimit = 0;
    int32_t bitrateMode = 0;
    int32_t keyFrameIntervalMs = 2000;
    int32_t audioSampleRate = 0;
    int32_t audioChannels = 0;
    int32_t audioOutputChannels = 0;
    int32_t audioSourceLayout = TRANSCODE_SOURCE_AUDIO_LAYOUT_UNSPECIFIED;
    int64_t audioBitrate = 128000;
    int32_t audioResampler = 0;
    bool deepValidation = false;
    bool remuxAllAudioTracks = false;
    bool encodeAllAudioTracks = false;
};

struct TranscodeSnapshot {
    OperationFailureInfo cleanupFailure;
    int32_t state = 1;
    std::string stage = "prepare";
    std::string detail;
    int32_t errorCode = 0;
    double progress = 0;
    int64_t frames = 0;
    int64_t bytes = 0;
    int32_t outputWidth = 0;
    int32_t outputHeight = 0;
    bool audioCopied = false;
    bool recoverableOutput = false;
    bool cleanupUnconfirmed = false;
    double elapsedMs = 0;
    double firstFrameMs = -1;
    double fps = 0;
    double speed = 0;
    double remainingSeconds = -1;
    double decoderWaitMs = 0;
    double encoderInputWaitMs = 0;
    double encoderOutputWaitMs = 0;
    int64_t copiedBytes = 0;
    int64_t fileBytes = 0;
    std::vector<TranscodeMetrics::Measurement> diagnostics;
    std::string decoderName;
    std::string encoderName;
    int64_t availableBytes = -1;
    int64_t estimatedBytes = -1;
    int32_t sourceWidth = 0;
    int32_t sourceHeight = 0;
    int64_t durationUs = 0;
    double sourceFrameRate = 0;
    std::string sourceMime;
    std::vector<std::string> audioTracks;
    std::vector<int32_t> audioTrackIds;
    int32_t selectedAudioChannels = 0;
    std::vector<std::string> subtitleTracks;
    int64_t minBitrate = 0;
    int64_t maxBitrate = 0;
    int64_t audioBytes = 0;
    int32_t audioMode = 0;
    int64_t outputDurationUs = 0;
    std::string outputValidation;
    std::string sampleValidation;
    std::vector<std::string> validationNotes;
    std::vector<std::string> samplePoints;
    int64_t expectedDurationUs = 0;
    int32_t previewWidth = 0;
    int32_t previewHeight = 0;
    std::vector<uint8_t> previewRgba;
    int32_t originalWidth = 0;
    int32_t originalHeight = 0;
    int64_t previewTimeMs = 0;
    std::vector<uint8_t> originalRgba;
    int64_t droppedFrames = 0;
};

class TranscodeJob {
public:
    explicit TranscodeJob(TranscodeOptions options, std::chrono::milliseconds stallLimit = std::chrono::seconds(30));
    ~TranscodeJob();
    void Run();
    bool Cancel();
    TranscodeSnapshot Snapshot() const;
    void DiscardPreviewPixels()
    {
        std::lock_guard<std::mutex> lock(snapshotMutex_);
        std::vector<uint8_t>().swap(snapshot_.previewRgba);
        std::vector<uint8_t>().swap(snapshot_.originalRgba);
    }

private:
    using Format = std::unique_ptr<OH_AVFormat, decltype(&OH_AVFormat_Destroy)>;
    bool ReadTracks(int32_t trackCount);
    bool ReadAudioTrack(int32_t index, OH_AVFormat *track);
    bool ValidateSourceColor();
    bool ConnectSurface();
    bool SubmitSurfaceFrame(bool eos, bool &advanced);
    bool SubmitGpuFrame(bool &advanced);
    bool SubmitPendingGpuFrame(bool &advanced);
    bool QueueGpuFrame(bool &advanced);
    bool NotifyGpuRangeEnd(bool &advanced);
    bool ValidateGpuOutputResolution();
    bool ProcessBufferFrame(OH_AVBuffer *input, OH_AVCodecBufferAttr &attr);
    bool OpenSource();
    bool ReadSourceMetadata();
    bool ReadVideoProperties();
    bool ValidateSelectedAudioTrack();
    void UpdateVideoProgress(const OH_AVCodecBufferAttr &attr);
    bool InitializeDemuxer();
    bool InitializeAudioPipelines();
    bool AddEncodedAudioTracks();
    bool ConfigureCodecs();
    bool ConfigureEncoderFormat();
    bool StartCodecs();
    bool RegisterCodecCallbacks();
    bool CheckCodecCallbacks();
    int32_t AcquireCodecBuffer(bool encoder, bool input, TranscodeCodecBuffer &buffer);
    bool CheckStorage(bool initial);
    bool ValidateEncoder(OH_AVCapability *capability);
    bool InspectCodecs();
    bool InspectAudio();
    bool StartMuxer();
    bool FeedDecoder(bool &advanced);
    bool DrainDecoder(bool &advanced);
    bool SubmitDecodedFrame(bool &advanced);
    bool SubmitBufferFrame(bool eos, bool sendEmptyEos, bool &advanced);
    bool DrainEncoder(bool &advanced);
    bool CopyAudio(bool &advanced);
    bool PumpAudio(bool &advanced);
    bool AudioPipelinesReady() const;
    bool CopyRemuxAudio(bool &advanced);
    bool CopyRemuxAudioSample(size_t index, bool &advanced);
    bool InitializeRemuxAudioTracks();
    bool WriteCopiedAudioSample(OH_AVCodecBufferAttr &attr);
    bool ReadLayout(OH_AVFormat *format, TranscodeFrames::Layout &layout);
    bool Check(int32_t result, const char *operation);
    bool Fail(const char *operation, int32_t result = -1);
    bool FinalizeOutput();
    bool ValidateOutput();
    bool ReadOutputDescription(OH_AVSource *output, int32_t &count, int64_t &duration);
    bool ValidateOutputDecodeSamples(OH_AVSource *output, int32_t count, int64_t duration);
    bool ValidateOutputSamples(int32_t videoTrack, int64_t durationUs, double frameRate);
    bool ValidateOutputTrack(OH_AVFormat *format, int32_t type, int32_t audioOrdinal);
    bool ValidateOutputTracks(OH_AVSource *source, int32_t count, int32_t expectedTracks);
    void ValidateOutputMetadata(OH_AVFormat *format, int32_t type, int32_t audioOrdinal);
    void ValidateOutputAudioMetadata(OH_AVFormat *format, int32_t audioOrdinal);
    void AddValidationNote(const std::string &note);
    bool ConfigureTimeRange();
    bool DiscardOutsideRange(bool &advanced);
    void Complete(bool success);
    void ReleaseCodecs();
    void RecordCleanup(const char *stage, int32_t result, bool unconfirmed = false);
    void Cleanup();
    void PublishDiagnostics();
    bool RunPreview();
    bool CapturePreview();
    bool BuildPreview(const TranscodeFrames::Layout &input, bool original,
        TranscodeFrames::Layout &output, std::vector<uint8_t> &rgba);
    bool RunCodecPipeline();
    bool RunRemux();
    bool InitializeRemuxOutput();
    bool CopyVideoSample(bool &advanced);
    bool CheckPipelineProgress(bool advanced, TranscodeMetrics::Clock::time_point &lastProgress, const char *detail);
    double OutputFrameRate() const;
    bool DropFrame(bool &advanced);

    TranscodeOptions options_;
    const std::chrono::milliseconds stallLimit_;
    mutable std::mutex snapshotMutex_;
    TranscodeSnapshot snapshot_;
    std::atomic<bool> cancelled_ { false };
    // Kept alive through Stop/Destroy, including callbacks racing with cancellation.
    TranscodeWakeSignal wakeSignal_;
    TranscodeCodecCallbacks codecCallbacks_;
    NativeHandle<OH_AVSource, OH_AVSource_Destroy> source_;
    NativeHandle<OH_AVDemuxer, OH_AVDemuxer_Destroy> demuxer_;
    NativeHandle<OH_AVCodec, OH_VideoDecoder_Destroy> decoder_;
    NativeHandle<OH_AVCodec, OH_VideoEncoder_Destroy> encoder_;
    NativeHandle<OH_AVMuxer, OH_AVMuxer_Destroy> muxer_;
    NativeHandle<OHNativeWindow, OH_NativeWindow_DestroyNativeWindow> encoderWindow_;
    std::unique_ptr<TranscodeGpuProcessor> gpu_;
    bool gpuPending_ = false;
    bool gpuEos_ = false;
    int64_t gpuPts_ = 0;
    NativeHandle<OH_AVBuffer, OH_AVBuffer_Destroy> audioBuffer_;
    Format videoFormat_ { nullptr, OH_AVFormat_Destroy };
    Format audioFormat_ { nullptr, OH_AVFormat_Destroy };
    int32_t videoTrack_ = -1;
    int32_t audioTrack_ = -1;
    std::vector<int32_t> remuxAudioSourceTracks_;
    std::vector<int32_t> remuxAudioMuxTracks_;
    std::vector<Format> remuxAudioFormats_;
    std::vector<uint8_t> remuxAudioDone_;
    int32_t muxVideoTrack_ = -1;
    int32_t muxAudioTrack_ = -1;
    std::vector<int32_t> audioPipelineTracks_;
    std::vector<Format> audioPipelineFormats_;
    std::vector<int32_t> audioMuxTracks_;
    int64_t durationUs_ = 0;
    int64_t sourceStartUs_ = 0;
    int64_t rangeStartUs_ = 0;
    int64_t rangeEndUs_ = 0;
    int64_t selectedDurationUs_ = 0;
    int64_t videoPositionUs_ = 0;
    int64_t audioPositionUs_ = 0;
    int32_t sourceWidth_ = 0;
    int32_t sourceHeight_ = 0;
    int32_t targetWidth_ = 0;
    int32_t targetHeight_ = 0;
    int32_t rotation_ = 0;
    double frameRate_ = 30;
    int64_t lastSubmittedPts_ = -1;
    NativeHandle<OH_AVBuffer, OH_AVBuffer_Destroy> videoCopyBuffer_;
    bool decoderInputDone_ = false;
    bool decoderOutputDone_ = false;
    bool encoderOutputDone_ = false;
    bool encoderEosSent_ = false;
    bool audioDone_ = true;
    bool muxStarted_ = false;
    bool decoderStarted_ = false;
    bool encoderStarted_ = false;
    // 只借用codec输出。等待编码器空闲输入时暂存一帧，限制内存和缓冲积压。
    OH_AVBuffer *pendingDecoded_ = nullptr;
    uint32_t pendingDecodedIndex_ = 0;
    OH_AVCodecBufferAttr pendingDecodedAttr_ {};
    TranscodeFrames::Layout decodedLayout_;
    TranscodeFrames::Layout encodedLayout_;
    bool layoutsValid_ = false;
    TranscodeMetrics::Diagnostics diagnostics_;
    TranscodeMetrics::Clock::time_point startedAt_ {};
    TranscodeMetrics::Clock::time_point publishedAt_ {};
    TranscodeMetrics::Clock::time_point storageCheckedAt_ {};
    std::vector<std::unique_ptr<TranscodeAudioPipeline>> audioPipelines_;
};
#endif
