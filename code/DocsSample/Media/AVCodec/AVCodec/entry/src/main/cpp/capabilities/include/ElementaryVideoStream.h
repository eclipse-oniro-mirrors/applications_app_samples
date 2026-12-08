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

#ifndef AVCODEC_SAMPLE_ELEMENTARY_VIDEO_STREAM_H
#define AVCODEC_SAMPLE_ELEMENTARY_VIDEO_STREAM_H

#include <cstddef>
#include <cstdint>
#include <vector>

class ElementaryVideoStream {
public:
    enum class Codec { MPEG2, MPEG4_PART2, AVC, HEVC };

    virtual ~ElementaryVideoStream() = default;

    struct Metadata {
        int32_t width = 0;
        int32_t height = 0;
        double frameRate = 0;
        int64_t durationUs = 0;
    };

    struct Sample {
        // offset指向图像样本，size为ReadSample输出的总字节数，包含跳转后补送的配置。
        int64_t offset = 0;
        int32_t size = 0;
        int64_t ptsUs = 0;
        bool keyFrame = false;
    };

    enum class SeekMode { PREVIOUS_SYNC, NEXT_SYNC, CLOSEST_SYNC };

    // 在调用期间建立索引，调用方持有文件描述符并在播放期间保持其可读。
    bool Open(int32_t fd, int64_t offset, int64_t size);
    // 返回码流尺寸、平均帧率和按展示时间戳计算的时长。
    const Metadata &GetMetadata() const;
    // 返回解析索引时识别的编解码类型。
    Codec GetCodec() const;
    // 获取当前输入样本，读到末尾时返回空指针。
    const Sample *Peek() const;
    // 读取当前样本，调用Advance后才移动到下一样本。
    bool ReadSample(uint8_t *destination, int32_t capacity) const;
    // 成功读取后推进一次。
    void Advance();
    // 定位到目标时间前、后或最近的I帧。
    bool Seek(int64_t positionUs, SeekMode mode);
    // 从已建索引读取最近的I帧和所需配置。调用方持有同一文件的fd，读取不改变播放游标。
    bool ReadClosestSyncSample(int32_t fd, int64_t positionUs, uint8_t *destination, int32_t capacity,
        Sample &sample) const;

protected:
    explicit ElementaryVideoStream(Codec codec);
    static constexpr size_t MAX_SAMPLE_COUNT = 1'000'000;
    static bool ReadRange(int32_t fd, int64_t offset, uint8_t *destination, size_t size);

    struct IndexedSample {
        Sample sample;
        int64_t configOffset = 0;
        int32_t configSize = 0;
    };

    Metadata metadata_;
    std::vector<IndexedSample> samples_;

private:
    virtual bool BuildIndex(int32_t fd, int64_t offset, int64_t end) = 0;

    Codec codec_;
    size_t cursor_ = 0;
    int32_t fd_ = -1;
    int32_t currentConfigSize_ = 0;
    int64_t seekStartPtsUs_ = 0;
    Sample current_;

    size_t FindSyncSample(int64_t positionUs, SeekMode mode) const;
    static bool ReadIndexedSample(int32_t fd, const IndexedSample &indexed, int32_t configSize,
        uint8_t *destination, int32_t capacity);
    void SetCurrent(bool restart);
};

#endif
