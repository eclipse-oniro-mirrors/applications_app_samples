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

#ifndef AVCODEC_WIKI_BUFFER_RENDERER_H
#define AVCODEC_WIKI_BUFFER_RENDERER_H

#include <multimedia/player_framework/native_avbuffer.h>
#include <native_buffer/native_buffer.h>
#include <native_window/external_window.h>

namespace VideoPlayerWiki {
class BufferRenderer {
public:
    explicit BufferRenderer(OHNativeWindow *window, int32_t rotation) : window_(window), rotation_(rotation) {}

    // 读取解码器报告的可见尺寸和源Buffer行布局。
    bool Configure(OH_AVFormat *format);
    // 按当前帧的实际像素格式拷贝并提交窗口Buffer。
    bool Present(OH_AVBuffer *buffer, const OH_AVCodecBufferAttr &attr);

private:
    bool SetWindowFormat(int32_t format);
    bool CopyFrame(OHNativeWindowBuffer *target, OH_NativeBuffer *sourceBuffer, const uint8_t *source,
        size_t rowBytes);
    bool CopyPixels(OH_NativeBuffer *target, size_t targetSize, const uint8_t *source, size_t rowBytes) const;

    OHNativeWindow *window_;
    int32_t rotation_;
    int32_t width_ = 0;
    int32_t height_ = 0;
    int32_t stride_ = 0;
    int32_t sliceHeight_ = 0;
    int32_t fallbackFormat_ = 0;
    int32_t windowFormat_ = 0;
    bool metadataFailureLogged_ = false;
};

} // namespace VideoPlayerWiki

#endif
