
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

#include "audio_decoder.h"
#include "codec_capability.h"
// [Start AudioDecoder::IncludeDrmHeaders]
#include <multimedia/drm_framework/native_mediakeysystem.h>
#include <multimedia/drm_framework/native_mediakeysession.h>
#include <multimedia/drm_framework/native_drm_err.h>
#include <multimedia/drm_framework/native_drm_common.h>
// [End AudioDecoder::IncludeDrmHeaders]
// [Start AudioDecoder::IncludeCencHeaders]
#include <multimedia/player_framework/native_cencinfo.h>
// [End AudioDecoder::IncludeCencHeaders]

#undef LOG_TAG
#define LOG_TAG "AudioDecoder"

AudioDecoder::~AudioDecoder()
{
    Release();
}

// [Start AudioDecoder::Create]
int32_t AudioDecoder::Create(const std::string &codecMime)
{
    // 设置判定是否为编码。false表示当前是解码。
    constexpr bool isEncoder = false;
    // 通过mime type创建解码器。此处传入的mime type以实际解码格式为准。
    decoder_ = OH_AudioCodec_CreateByMime(codecMime.c_str(), isEncoder);
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Create failed");
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::Create]

// [Start AudioDecoder::CreateByName]
int32_t AudioDecoder::CreateByName(const std::string &codecMime)
{
    // 通过codec name创建解码器。
    OH_AVCapability *capability = OH_AVCodec_GetCapability(codecMime.c_str(), false);
    CHECK_AND_RETURN_RET_LOG(capability != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "GetCapability failed");
    const char *name = OH_AVCapability_GetName(capability);
    decoder_ = OH_AudioCodec_CreateByName(name);
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "CreateByName failed");
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::CreateByName]

// [Start AudioDecoder::SetCallback]
int32_t AudioDecoder::SetCallback(CodecUserData *codecUserData)
{
    // 异步模式下回调由codec内部线程触发并访问传入的userData；须先停止解码器再销毁该上下文，避免回调访问已释放的对象。
    int32_t ret = AV_ERR_OK;
    ret = OH_AudioCodec_RegisterCallback(decoder_,
                                         {SampleCallback::OnCodecError, SampleCallback::OnCodecFormatChange,
                                          SampleCallback::OnNeedInputBuffer, SampleCallback::OnNewOutputBuffer},
                                         codecUserData);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Set callback failed, ret: %{public}d", ret);

    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::SetCallback]

// [Start AudioDecoder::SetDecryptionConfig]
int32_t AudioDecoder::SetDecryptionConfig()
{
    // 根据DRM信息创建指定的DRM系统，以创建“com.clearplay.drm”为例。
    MediaKeySystem *system = nullptr;
    int32_t ret = OH_MediaKeySystem_Create("com.clearplay.drm", &system);
    CHECK_AND_RETURN_RET_LOG(ret == DRM_ERR_OK && system != nullptr, AVCODEC_SAMPLE_ERR_ERROR,
        "Create media key system failed, ret: %{public}d", ret);
    
    // 创建解密会话。
    MediaKeySession *session = nullptr;
    DRM_ContentProtectionLevel contentProtectionLevel = CONTENT_PROTECTION_LEVEL_SW_CRYPTO;
    ret = OH_MediaKeySystem_CreateMediaKeySession(system, &contentProtectionLevel, &session);
    CHECK_AND_RETURN_RET_LOG(ret == DRM_ERR_OK && session != nullptr, AVCODEC_SAMPLE_ERR_ERROR,
        "Create media key session failed, ret: %{public}d", ret);
    
    // 获取许可证请求、设置许可证响应等。
    // 设置解密配置，即将解密会话、安全通路标志（当前音频解密不支持安全通路，应设置为false）设置到解码器中。
    bool secureAudio = false;
    ret = OH_AudioCodec_SetDecryptionConfig(decoder_, session, secureAudio);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR,
        "Set decryption config failed, ret: %{public}d", ret);

    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::SetDecryptionConfig]

// [Start AudioDecoder::Configure]
int32_t AudioDecoder::Configure(const SampleInfo &sampleInfo)
{
    // 解码能力表可能未完整列出部分容器编码格式的采样率/声道信息。
    // 解码器Configure调用的返回值才是最终判定依据，此处仅将能力查询结果作为参考日志。
    if (!CodecCapability::ValidateAudioConfiguration(sampleInfo, false)) {
        AVCODEC_SAMPLE_LOGW("Audio capability query did not fully describe mime: %{public}s; "
            "continue with decoder configure", sampleInfo.audio.audioCodecMime.c_str());
    }
    // format仅用于本次Configure；所有失败路径和成功路径都要在返回前销毁。
    auto format = std::shared_ptr<OH_AVFormat>(OH_AVFormat_Create(), OH_AVFormat_Destroy);
    CHECK_AND_RETURN_RET_LOG(format != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "AVFormat create failed");

    // 必选：采样格式、声道数、声道布局、采样率。
    OH_AVFormat_SetIntValue(format.get(), OH_MD_KEY_AUDIO_SAMPLE_FORMAT, SAMPLE_S16LE);
    OH_AVFormat_SetIntValue(format.get(), OH_MD_KEY_AUD_CHANNEL_COUNT, sampleInfo.audio.audioChannelCount);
    OH_AVFormat_SetLongValue(format.get(), OH_MD_KEY_CHANNEL_LAYOUT, sampleInfo.audio.audioChannelLayout);
    OH_AVFormat_SetIntValue(format.get(), OH_MD_KEY_AUD_SAMPLE_RATE, sampleInfo.audio.audioSampleRate);
    if (sampleInfo.audio.audioBlockAlign > 0) {
        CHECK_AND_RETURN_RET_LOG(OH_AVFormat_SetIntValue(format.get(), OH_MD_KEY_BLOCK_ALIGN,
            sampleInfo.audio.audioBlockAlign), AVCODEC_SAMPLE_ERR_ERROR, "Set audio block alignment failed");
    }
    // 可选：同步模式，按需设置。
    if (sampleInfo.codec.codecSyncMode) {
        OH_AVFormat_SetIntValue(format.get(), OH_MD_KEY_ENABLE_SYNC_MODE, sampleInfo.codec.codecSyncMode);
    }

    // 可选：编解码器特定数据（codec config），由解封装获取，没有则不设置。
    if (sampleInfo.audio.codecConfigLen > 0 &&
        sampleInfo.audio.codecConfig.size() >= sampleInfo.audio.codecConfigLen) {
        OH_AVFormat_SetBuffer(format.get(), OH_MD_KEY_CODEC_CONFIG, sampleInfo.audio.codecConfig.data(),
            sampleInfo.audio.codecConfigLen);
    }

    // 配置解码器。
    int ret = OH_AudioCodec_Configure(decoder_, format.get());
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Config failed, ret: %{public}d", ret);

    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::Configure]

int32_t AudioDecoder::Config(const SampleInfo &sampleInfo, CodecUserData *codecUserData)
{
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");
    CHECK_AND_RETURN_RET_LOG(codecUserData != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Invalid param: codecUserData");

    int32_t ret = Configure(sampleInfo);
    CHECK_AND_RETURN_RET_LOG(ret == AVCODEC_SAMPLE_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Configure failed");

    if (!sampleInfo.codec.codecSyncMode) {
        ret = SetCallback(codecUserData);
        CHECK_AND_RETURN_RET_LOG(ret == AVCODEC_SAMPLE_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR,
                                 "Set callback failed, ret: %{public}d", ret);
    }

    // [Start AudioDecoder::Config]
    {
        // 解码器就绪。
        int ret = OH_AudioCodec_Prepare(decoder_);
        CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Prepare failed, ret: %{public}d", ret);
    }
    // [End AudioDecoder::Config]

    return AVCODEC_SAMPLE_ERR_OK;
}

int32_t AudioDecoder::ValidateConfiguration(const SampleInfo &sampleInfo)
{
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");
    return Configure(sampleInfo);
}

// [Start AudioDecoder::GetInputBuffer]
int32_t AudioDecoder::GetInputBuffer(CodecBufferInfo &info, int64_t timeoutUs)
{
    info.buffer = nullptr;
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");
    const int32_t ret = OH_AudioCodec_QueryInputBuffer(decoder_, &info.bufferIndex, timeoutUs);
    if (ret == AV_ERR_TRY_AGAIN_LATER) {
        AVCODEC_SAMPLE_LOGD("Get input buffer timeout.");
        return AVCODEC_SAMPLE_ERR_AGAIN;
    }
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR,
        "Query input buffer failed, ret: %{public}d", ret);
    OH_AVBuffer *buffer = OH_AudioCodec_GetInputBuffer(decoder_, info.bufferIndex);
    CHECK_AND_RETURN_RET_LOG(buffer != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Input buffer is null");
    // Buffer和索引成对保存，调用PushInputBuffer后不能继续访问该Buffer。
    info.buffer = buffer;
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::GetInputBuffer]

// [Start AudioDecoder::GetOutputBuffer]
int32_t AudioDecoder::GetOutputBuffer(CodecBufferInfo &info, int64_t timeoutUs, const EosOutputCallback &onEosOutput)
{
    info.buffer = nullptr;
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");
    OH_AVErrCode ret = OH_AudioCodec_QueryOutputBuffer(decoder_, &info.bufferIndex, timeoutUs);
    if (ret == AV_ERR_TRY_AGAIN_LATER) {
        // 超时通常说明等待时间过短，或已有输出Buffer未及时归还导致codec暂无可用Buffer。
        AVCODEC_SAMPLE_LOGD("Get output buffer timeout.");
        return AVCODEC_SAMPLE_ERR_AGAIN;
    }
    if (ret != AV_ERR_OK) {
        AVCODEC_SAMPLE_LOGE("query output buffer failed, ret: %{public}d", ret);
        return AVCODEC_SAMPLE_ERR_ERROR;
    }

    OH_AVBuffer *outputBuf = OH_AudioCodec_GetOutputBuffer(decoder_, info.bufferIndex);
    CHECK_AND_RETURN_RET_LOG(outputBuf != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Get output buffer failed");

    ret = OH_AVBuffer_GetBufferAttr(outputBuf, &info.attr);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR,
        "Get output buffer attr failed, ret: %{public}d", ret);
    info.buffer = outputBuf;

    if ((info.attr.flags & AVCODEC_BUFFER_FLAGS_EOS) && info.attr.size > 0 && onEosOutput) {
        onEosOutput(info);
    }
    if (info.attr.flags & AVCODEC_BUFFER_FLAGS_EOS) {
        // EOS输出也必须归还，之后不再访问outputBuf或该索引。
        OH_AudioCodec_FreeOutputBuffer(decoder_, info.bufferIndex);
        info.buffer = nullptr;
        AVCODEC_SAMPLE_LOGI("Out buffer end");
        // 解码输出结束。
        return AVCODEC_SAMPLE_ERR_END;
    }
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::GetOutputBuffer]

// [Start AudioDecoder::Start]
int32_t AudioDecoder::Start()
{
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");

    int ret = OH_AudioCodec_Start(decoder_);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Start failed, ret: %{public}d", ret);
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::Start]

// [Start AudioDecoder::SetAVBuffer]
void AudioDecoder::SetAVBuffer(OH_AVBuffer *buffer)
{
    uint32_t keyIdLen = DRM_KEY_ID_SIZE;
    uint8_t keyId[] = {
        0xd4, 0xb2, 0x01, 0xe4, 0x61, 0xc8, 0x98, 0x96,
        0xcf, 0x05, 0x22, 0x39, 0x8d, 0x09, 0xe6, 0x28};
    uint32_t ivLen = DRM_KEY_IV_SIZE;
    uint8_t iv[] = {
        0xbf, 0x77, 0xed, 0x51, 0x81, 0xde, 0x36, 0x3e,
        0x52, 0xf7, 0x20, 0x4f, 0x72, 0x14, 0xa3, 0x95};
    uint32_t encryptedBlockCount = 0;
    uint32_t skippedBlockCount = 0;
    uint32_t firstEncryptedOffset = 0;
    uint32_t subsampleCount = 1;
    DrmSubsample subsamples[1] = { { .clearHeaderLen = 0x10, .payLoadLen = 0x16 } };
    // 创建CencInfo实例。
    OH_AVCencInfo *cencInfo = OH_AVCencInfo_Create();
    if (cencInfo == nullptr) {
        // 异常处理。
    }
    // 设置解密算法。
    OH_AVErrCode errNo = OH_AVCencInfo_SetAlgorithm(cencInfo, DRM_ALG_CENC_AES_CTR);
    if (errNo != AV_ERR_OK) {
        // 异常处理。
    }
    // 设置KeyId和Iv。
    errNo = OH_AVCencInfo_SetKeyIdAndIv(cencInfo, keyId, keyIdLen, iv, ivLen);
    if (errNo != AV_ERR_OK) {
        // 异常处理。
    }
    // 设置Sample信息。
    errNo = OH_AVCencInfo_SetSubsampleInfo(cencInfo, encryptedBlockCount, skippedBlockCount, firstEncryptedOffset,
        subsampleCount, subsamples);
    if (errNo != AV_ERR_OK) {
        // 异常处理。
    }
    // 设置模式：KeyId、Iv和SubSamples已被设置。
    errNo = OH_AVCencInfo_SetMode(cencInfo, DRM_CENC_INFO_KEY_IV_SUBSAMPLES_SET);
    if (errNo != AV_ERR_OK) {
        // 异常处理。
    }
    // 将CencInfo设置到AVBuffer中。
    errNo = OH_AVCencInfo_SetAVBuffer(cencInfo, buffer);
    if (errNo != AV_ERR_OK) {
        // 异常处理。
    }
    // 销毁CencInfo实例。
    errNo = OH_AVCencInfo_Destroy(cencInfo);
    if (errNo != AV_ERR_OK) {
        // 异常处理。
    }
    cencInfo = nullptr;
}
// [End AudioDecoder::SetAVBuffer]

// [Start AudioDecoder::PushInputBuffer]
int32_t AudioDecoder::PushInputBuffer(CodecBufferInfo &info)
{
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");
    CHECK_AND_RETURN_RET_LOG(info.buffer != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Input buffer is null");
    int32_t ret = OH_AVBuffer_SetBufferAttr(info.buffer, &info.attr);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Set avbuffer attr failed");
    ret = OH_AudioCodec_PushInputBuffer(decoder_, info.bufferIndex);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Push input data failed");
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::PushInputBuffer]

// [Start AudioDecoder::FreeOutputBuffer]
int32_t AudioDecoder::FreeOutputBuffer(const CodecBufferInfo &info)
{
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");

    int32_t ret = AVCODEC_SAMPLE_ERR_OK;
    ret = OH_AudioCodec_FreeOutputBuffer(decoder_, info.bufferIndex);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Free output data failed");
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::FreeOutputBuffer]

// [Start AudioDecoder::Flush]
int32_t AudioDecoder::Flush()
{
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");

    // 刷新解码器，清空当前队列，之后需要调用Start()重新开始解码。
    int32_t ret = OH_AudioCodec_Flush(decoder_);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Flush failed, ret: %{public}d", ret);
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::Flush]

// [Start AudioDecoder::Reset]
int32_t AudioDecoder::Reset()
{
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");

    // 重置解码器，之后需要重新调用Configure()配置、Start()启动。
    int32_t ret = OH_AudioCodec_Reset(decoder_);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Reset failed, ret: %{public}d", ret);
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::Reset]

// [Start AudioDecoder::Stop]
int32_t AudioDecoder::Stop()
{
    CHECK_AND_RETURN_RET_LOG(decoder_ != nullptr, AVCODEC_SAMPLE_ERR_ERROR, "Decoder is null");

    int32_t ret = OH_AudioCodec_Stop(decoder_);
    CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, AVCODEC_SAMPLE_ERR_ERROR, "Stop failed, ret: %{public}d", ret);
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::Stop]

// [Start AudioDecoder::Release]
int32_t AudioDecoder::Release()
{
    if (decoder_ != nullptr) {
        // 销毁前刷新并停止解码器，不可重复destroy。
        Flush();
        Stop();
        const int32_t ret = OH_AudioCodec_Destroy(decoder_);
        decoder_ = nullptr;
        CHECK_AND_RETURN_RET_LOG(ret == AV_ERR_OK, ret,
            "Destroy failed, ret: %{public}d", ret);
    }
    return AVCODEC_SAMPLE_ERR_OK;
}
// [End AudioDecoder::Release]
