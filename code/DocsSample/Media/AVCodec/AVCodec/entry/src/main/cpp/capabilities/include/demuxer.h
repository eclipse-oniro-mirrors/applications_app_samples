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

#ifndef DEMUXER_H
#define DEMUXER_H

#include <algorithm>
#include <memory>
#include <mutex>
#include <optional>
#include "ElementaryVideoStream.h"
#include "napi/native_api.h"
#include "multimedia/player_framework/native_avdemuxer.h"
#include "multimedia/drm_framework/native_drm_common.h"
#include "sample_info.h"
#include "dfx/error/av_codec_sample_error.h"
#include "av_codec_sample_log.h"


// 将裸码流解析器识别出的类型转换为系统编解码器MIME。
const char *GetElementaryVideoMime(ElementaryVideoStream::Codec codec);

class Demuxer {
public:
    Demuxer() = default;
    ~Demuxer();
    // 从输入源读取轨道信息，系统无法识别的本地MPEG-4 Part 2裸码流由分帧器处理。
    int32_t Create(SampleInfo &sampleInfo);
    // 读取指定轨道的一帧到codec提供的输入Buffer。buffer只在本次调用期间写入，随后由调用方推回codec。
    int32_t ReadSample(int32_t trackId, OH_AVBuffer *buffer, OH_AVCodecBufferAttr &attr);
    // 销毁Demuxer和Source；调用后轨道ID与格式对象不再有效。
    int32_t Release();
    int32_t GetVideoTrackId();
    int32_t GetAudioTrackId();
    // 播放预览共享已建索引，读取时使用自己的fd。
    std::shared_ptr<const ElementaryVideoStream> GetElementaryStream() const;
    int32_t GetAudioTrackInfo(int32_t trackIndex, AudioSampleInfo &audioInfo);
    // 切换音轨前先验证目标轨道，失败时保持当前选轨及元数据不变。
    int32_t SelectAudioTrack(int32_t trackIndex, SampleInfo &info);
    // 主动获取DRM信息（uuid及对应pssh），供设置解码器解密配置前创建MediaKeySystem、MediaKeySession使用。
    int32_t GetMediaKeySystemInfo(DRM_MediaKeySystemInfo &mediaKeySystemInfo);
    // 按容器同步帧定位。成功后需要同步刷新解码器和业务侧已缓存的旧帧。
    int32_t Seek(int64_t positionMs, OH_AVSeekMode mode = SEEK_MODE_NEXT_SYNC);

private:
    // 由SampleInfo创建Source。按uri、自定义数据源（沙箱文件路径）、fd的优先级选择输入方式。
    int32_t CreateSource(SampleInfo &info);
    int32_t OpenElementaryStream(SampleInfo &info);
    int32_t ReadElementarySample(int32_t trackId, OH_AVBuffer *buffer, OH_AVCodecBufferAttr &attr);
    int32_t CorrectAudioTimestamp(int32_t trackId, OH_AVBuffer *buffer, OH_AVCodecBufferAttr &attr);
    int32_t GetTrackInfo(std::shared_ptr<OH_AVFormat> sourceFormat, SampleInfo &info);
    std::shared_ptr<OH_AVFormat> GetTrackFormat(int32_t index);
    int GetTrackType(std::shared_ptr<OH_AVFormat> trackFormat);
    int32_t PopulateAudioTrackInfo(std::shared_ptr<OH_AVFormat> trackFormat, int32_t trackIndex,
        SampleInfo &info);
    void SaveTrackFormat(std::shared_ptr<OH_AVFormat> trackFormat, int32_t index, int32_t trackType,
        SampleInfo &info);
    void ProcessVideoTrack(std::shared_ptr<OH_AVFormat> trackFormat, int32_t index, SampleInfo &info);
    void ProcessAudioTrack(std::shared_ptr<OH_AVFormat> trackFormat, int32_t index, SampleInfo &info);
    void HandleCodecConfig(std::shared_ptr<OH_AVFormat> trackFormat, SampleInfo &info);
    void LogVideoConfig(const SampleInfo &info, const char *videoCodecMime);
    void LogAudioConfig(const SampleInfo &info, const char *audioCodecMime);
    void LogCodecConfigDetails(const SampleInfo &info);

    // Source必须晚于Demuxer销毁；两个句柄均由Release() 管理。
    OH_AVSource *source_ = nullptr;
    OH_AVDemuxer *demuxer_ = nullptr;
    // 分帧器借用调用方的fd，读样本和Seek共用demuxerMutex_。
    std::shared_ptr<ElementaryVideoStream> elementaryStream_;
    int32_t videoTrackId_ = -1;
    int32_t audioTrackId_ = -1;
    int64_t audioTimestampDivisor_ = 1;
    std::optional<int64_t> firstAudioTimestampUs_;
    bool audioTimestampDivisorVerified_ = false;
    // 保护读样本、选轨和Seek，防止多个工作线程同时改变Demuxer的游标。
    mutable std::mutex demuxerMutex_;
};

#endif
