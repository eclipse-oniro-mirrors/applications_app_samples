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

#include "TranscodeGpuProcessor.h"

#include "TranscodeGpuProcessor.h"

#include <algorithm>
#include <array>
#include <limits>
#include <GLES2/gl2ext.h>
#include <native_buffer/native_buffer.h>
#include "av_codec_sample_log.h"
#include "../../../../../common/graphics/GlProgram.h"

namespace {
constexpr int32_t COMPONENTS = 2;
constexpr int32_t VERTICES = 4;
constexpr int32_t MATRIX_ELEMENTS = 16;
constexpr int64_t NS_PER_US = 1000;
constexpr int32_t ROTATION_90 = 1;
constexpr int32_t ROTATION_270 = 3;
constexpr size_t WATERMARK_BYTES_PER_PIXEL = 4;
constexpr int32_t WATERMARK_MAX_SIDE = 4096;
constexpr GLfloat WATERMARK_HEIGHT_RATIO = 0.06F;
constexpr GLfloat WATERMARK_MARGIN_RATIO = 0.03F;
constexpr GLfloat WATERMARK_OPACITY = 0.85F;
constexpr GLfloat WATERMARK_FULL_SCALE = 1.0F;
constexpr GLenum TEXTURE_UNIT_OVERLAY = GL_TEXTURE1;
constexpr char VERTEX[] =
    "attribute vec2 position; attribute vec2 coordinate; uniform mat4 matrix; uniform vec4 crop;"
    "uniform int rotation; varying vec2 uv; void main(){ gl_Position=vec4(position,0.0,1.0);"
    "vec2 r=crop.xy+coordinate*crop.zw; vec2 t=r;"
    "if(rotation==1){t=vec2(1.0-r.y,r.x);}"
    "else if(rotation==2){t=vec2(1.0-r.x,1.0-r.y);}"
    "else if(rotation==3){t=vec2(r.y,1.0-r.x);}"
    "uv=(matrix*vec4(t,0.0,1.0)).xy; }";
constexpr char FRAGMENT[] =
    "#extension GL_OES_EGL_image_external : require\n"
    "precision mediump float; uniform samplerExternalOES source; uniform float grayscale;"
    "varying vec2 uv; void main(){ vec4 c=texture2D(source,uv);"
    "float y=dot(c.rgb,vec3(0.2126,0.7152,0.0722));"
    "gl_FragColor=vec4(mix(c.rgb,vec3(y),grayscale),1.0); }";
constexpr char OVERLAY_VERTEX[] =
    "attribute vec2 position; attribute vec2 coordinate; varying vec2 uv;"
    "void main(){ gl_Position=vec4(position,0.0,1.0); uv=coordinate; }";
constexpr char OVERLAY_FRAGMENT[] =
    "precision mediump float; uniform sampler2D overlay; uniform float opacity; varying vec2 uv;"
    "void main(){ gl_FragColor=vec4(1.0,1.0,1.0,texture2D(overlay,uv).a*opacity); }";
constexpr GLfloat POSITIONS[] = { -1, -1, 1, -1, -1, 1, 1, 1 };
constexpr GLfloat COORDINATES[] = { 0, 0, 1, 0, 0, 1, 1, 1 };
// 位图首行是文字上方。帧缓冲的原点在左下角，纵向翻转后文字才正立。
constexpr GLfloat OVERLAY_COORDINATES[] = { 0, 1, 1, 1, 0, 0, 1, 0 };
}

bool TranscodeGpuProcessor::Initialize(OHNativeWindow *encoder, int32_t width, int32_t height,
    int32_t targetWidth, int32_t targetHeight, int32_t resizeMode, bool grayscale, int32_t filter,
    int32_t rotation, const std::vector<uint8_t> &watermarkRgba, int32_t watermarkWidth, int32_t watermarkHeight)
{
    const bool swapped = rotation == ROTATION_90 || rotation == ROTATION_270;
    frameWidth_ = swapped ? height : width;
    frameHeight_ = swapped ? width : height;
    TranscodeFrames::Layout input { frameWidth_, frameHeight_, frameWidth_, frameHeight_ };
    TranscodeFrames::Layout output { targetWidth, targetHeight, targetWidth, targetHeight };
    uint64_t usage = 0;
    if (encoder == nullptr || rotation < 0 || rotation > ROTATION_270 ||
        OH_NativeWindow_NativeWindowHandleOpt(encoder, GET_USAGE, &usage) != 0 ||
        OH_NativeWindow_NativeWindowHandleOpt(encoder, SET_USAGE, usage | NATIVEBUFFER_USAGE_HW_RENDER) != 0 ||
        filter < 0 || filter > static_cast<int32_t>(TranscodeFrames::Filter::BILINEAR) ||
        !TranscodeFrames::PlanGeometry(input, output,
            static_cast<TranscodeFrames::ResizeMode>(resizeMode), geometry_) ||
        OH_NativeWindow_NativeWindowHandleOpt(encoder, SET_BUFFER_GEOMETRY, targetWidth, targetHeight) != 0 ||
        OH_NativeWindow_NativeWindowHandleOpt(encoder, SET_FORMAT, NATIVEBUFFER_PIXEL_FMT_RGBA_8888) != 0 ||
        OH_NativeWindow_SetColorSpace(encoder, OH_COLORSPACE_BT709_FULL) != 0 ||
        !egl_.Initialize(encoder)) { return false; }
    rotation_ = rotation;
    grayscale_ = grayscale;
    targetWidth_ = targetWidth;
    targetHeight_ = targetHeight;
    return CreateSourceTexture(filter) && CreateWatermarkTexture(watermarkRgba, watermarkWidth, watermarkHeight) &&
        CreateImage(width, height);
}

bool TranscodeGpuProcessor::CreateSourceTexture(int32_t filter)
{
    program_ = AvCodecGraphics::CreateProgram(VERTEX, FRAGMENT);
    if (program_ == 0) {
        return false;
    }
    glGenTextures(1, &texture_);
    if (texture_ == 0) {
        return false;
    }
    glBindTexture(GL_TEXTURE_EXTERNAL_OES, texture_);
    const GLint sampling = filter == 0 ? GL_NEAREST : GL_LINEAR;
    glTexParameteri(GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_MIN_FILTER, sampling);
    glTexParameteri(GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_MAG_FILTER, sampling);
    glTexParameteri(GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    return glGetError() == GL_NO_ERROR;
}

bool TranscodeGpuProcessor::CreateWatermarkTexture(const std::vector<uint8_t> &rgba, int32_t width,
    int32_t height)
{
    if (rgba.empty()) {
        return true;
    }
    const size_t expected = static_cast<size_t>(width) * static_cast<size_t>(height) * WATERMARK_BYTES_PER_PIXEL;
    if (width <= 0 || height <= 0 || width > WATERMARK_MAX_SIDE || height > WATERMARK_MAX_SIDE ||
        rgba.size() != expected) {
        return false;
    }
    overlayProgram_ = AvCodecGraphics::CreateProgram(OVERLAY_VERTEX, OVERLAY_FRAGMENT);
    glGenTextures(1, &overlayTexture_);
    if (overlayProgram_ == 0 || overlayTexture_ == 0) {
        return false;
    }
    glBindTexture(GL_TEXTURE_2D, overlayTexture_);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, width, height, 0, GL_RGBA, GL_UNSIGNED_BYTE, rgba.data());
    overlayWidth_ = width;
    overlayHeight_ = height;
    return glGetError() == GL_NO_ERROR;
}

bool TranscodeGpuProcessor::CreateImage(int32_t width, int32_t height)
{
    image_ = OH_NativeImage_Create(texture_, GL_TEXTURE_EXTERNAL_OES);
    if (image_ == nullptr || OH_NativeImage_AttachContext(image_, texture_) != 0 ||
        OH_ConsumerSurface_SetDefaultSize(image_, width, height) != 0) { return false; }
    const OH_OnFrameAvailableListener listener { this, &TranscodeGpuProcessor::OnFrame };
    if (OH_NativeImage_SetOnFrameAvailableListener(image_, listener) != 0) { return false; }
    window_ = OH_NativeImage_AcquireNativeWindow(image_);
    return window_ != nullptr && glGetError() == GL_NO_ERROR;
}

void TranscodeGpuProcessor::OnFrame(void *context)
{
    // No GL work or codec operations on the callback thread.
    auto *processor = static_cast<TranscodeGpuProcessor *>(context);
    processor->available_.fetch_add(1);
    if (processor->wakeSignal_ != nullptr) { processor->wakeSignal_->Notify(); }
}

bool TranscodeGpuProcessor::DrawTexture()
{
    std::array<GLfloat, MATRIX_ELEMENTS> matrix {};
    const int32_t transform = OH_NativeImage_GetTransformMatrixV2(image_, matrix.data());
    if (transform != 0) {
        AVCODEC_SAMPLE_LOGE("Read OpenGL transcode transform failed, code=%{public}d", transform);
        return false;
    }
    glViewport(0, 0, targetWidth_, targetHeight_);
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glViewport(geometry_.contentLeft, targetHeight_ - geometry_.contentTop - geometry_.contentHeight,
        geometry_.contentWidth, geometry_.contentHeight);
    glUseProgram(program_);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_EXTERNAL_OES, texture_);
    glUniform1i(glGetUniformLocation(program_, "source"), 0);
    glUniform1f(glGetUniformLocation(program_, "grayscale"), grayscale_ ? 1 : 0);
    glUniform1i(glGetUniformLocation(program_, "rotation"), rotation_);
    glUniformMatrix4fv(glGetUniformLocation(program_, "matrix"), 1, GL_FALSE, matrix.data());
    glUniform4f(glGetUniformLocation(program_, "crop"), static_cast<float>(geometry_.cropLeft) / frameWidth_,
        static_cast<float>(geometry_.cropTop) / frameHeight_, static_cast<float>(geometry_.cropWidth) / frameWidth_,
        static_cast<float>(geometry_.cropHeight) / frameHeight_);
    const GLint position = glGetAttribLocation(program_, "position");
    const GLint coordinate = glGetAttribLocation(program_, "coordinate");
    if (position < 0 || coordinate < 0) { return false; }
    glEnableVertexAttribArray(position);
    glEnableVertexAttribArray(coordinate);
    glVertexAttribPointer(position, COMPONENTS, GL_FLOAT, GL_FALSE, 0, POSITIONS);
    glVertexAttribPointer(coordinate, COMPONENTS, GL_FLOAT, GL_FALSE, 0, COORDINATES);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, VERTICES);
    glDisableVertexAttribArray(position);
    glDisableVertexAttribArray(coordinate);
    const GLenum error = glGetError();
    if (error != GL_NO_ERROR) {
        AVCODEC_SAMPLE_LOGE("OpenGL transcode draw failed, error=%{public}u", error);
    }
    return error == GL_NO_ERROR;
}

bool TranscodeGpuProcessor::DrawWatermark()
{
    if (overlayTexture_ == 0) {
        return true;
    }
    const auto wantedHeight = static_cast<GLfloat>(targetHeight_) * WATERMARK_HEIGHT_RATIO;
    const auto scale = std::min(WATERMARK_FULL_SCALE, wantedHeight / static_cast<GLfloat>(overlayHeight_));
    const int32_t height = std::max(1, static_cast<int32_t>(overlayHeight_ * scale));
    const int32_t width = std::max(1, static_cast<int32_t>(overlayWidth_ * scale));
    const int32_t margin = static_cast<int32_t>(static_cast<GLfloat>(targetHeight_) * WATERMARK_MARGIN_RATIO);
    glViewport(targetWidth_ - width - margin, margin, width, height);
    glUseProgram(overlayProgram_);
    glActiveTexture(TEXTURE_UNIT_OVERLAY);
    glBindTexture(GL_TEXTURE_2D, overlayTexture_);
    glUniform1i(glGetUniformLocation(overlayProgram_, "overlay"), TEXTURE_UNIT_OVERLAY - GL_TEXTURE0);
    glUniform1f(glGetUniformLocation(overlayProgram_, "opacity"), WATERMARK_OPACITY);
    const GLint position = glGetAttribLocation(overlayProgram_, "position");
    const GLint coordinate = glGetAttribLocation(overlayProgram_, "coordinate");
    if (position < 0 || coordinate < 0) { return false; }
    glEnableVertexAttribArray(position);
    glEnableVertexAttribArray(coordinate);
    glVertexAttribPointer(position, COMPONENTS, GL_FLOAT, GL_FALSE, 0, POSITIONS);
    glVertexAttribPointer(coordinate, COMPONENTS, GL_FLOAT, GL_FALSE, 0, OVERLAY_COORDINATES);
    glEnable(GL_BLEND);
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, VERTICES);
    glDisable(GL_BLEND);
    glDisableVertexAttribArray(position);
    glDisableVertexAttribArray(coordinate);
    const GLenum error = glGetError();
    if (error != GL_NO_ERROR) {
        AVCODEC_SAMPLE_LOGE("OpenGL transcode watermark draw failed, error=%{public}u", error);
    }
    return error == GL_NO_ERROR;
}

bool TranscodeGpuProcessor::Draw(int64_t timestampUs)
{
    if (!Available() || timestampUs < 0 || timestampUs > std::numeric_limits<int64_t>::max() / NS_PER_US) {
        return false;
    }
    const int32_t updateResult = OH_NativeImage_UpdateSurfaceImage(image_);
    if (updateResult != 0) {
        AVCODEC_SAMPLE_LOGE("Update OpenGL transcode image failed, code=%{public}d", updateResult);
        return false;
    }
    available_.fetch_sub(1);
    const int64_t timestampNs = timestampUs * NS_PER_US;
    return egl_.PrepareFrame(timestampNs) && DrawTexture() && DrawWatermark() && egl_.Present(timestampNs);
}

TranscodeGpuProcessor::~TranscodeGpuProcessor()
{
    // Decoder is stopped/destroyed first; keep the listener context alive through NativeImage destruction.
    if (image_ != nullptr) {
        (void)OH_NativeImage_UnsetOnFrameAvailableListener(image_);
        glFinish();
        (void)OH_NativeImage_DetachContext(image_);
        OH_NativeImage_Destroy(&image_);
    }
    if (texture_ != 0) { glDeleteTextures(1, &texture_); }
    if (overlayTexture_ != 0) { glDeleteTextures(1, &overlayTexture_); }
    if (program_ != 0) { glDeleteProgram(program_); }
    if (overlayProgram_ != 0) { glDeleteProgram(overlayProgram_); }
}
