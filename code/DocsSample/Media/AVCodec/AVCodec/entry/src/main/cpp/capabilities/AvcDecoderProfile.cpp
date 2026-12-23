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

#include "AvcDecoderProfile.h"
#include <cstddef>

namespace {
constexpr uint8_t AVC_CONFIG_VERSION = 1;
constexpr size_t AVC_CONFIG_SPS_COUNT_OFFSET = 5;
constexpr size_t AVC_CONFIG_SPS_OFFSET = 6;
constexpr size_t AVC_CONFIG_LENGTH_BYTES = 2;
constexpr uint8_t AVC_CONFIG_SPS_COUNT_MASK = 0x1F;
constexpr uint8_t NAL_UNIT_TYPE_MASK = 0x1F;
constexpr uint8_t NAL_FORBIDDEN_BIT = 0x80;
constexpr uint8_t NAL_SEQUENCE_PARAMETER_SET = 7;
constexpr size_t SPS_PROFILE_OFFSET = 1;
constexpr size_t SPS_FIXED_HEADER_BYTES = 4;
constexpr uint8_t PROFILE_HIGH_10 = 110;
constexpr uint8_t PROFILE_HIGH_422 = 122;
constexpr uint8_t PROFILE_HIGH_444_PREDICTIVE = 244;
constexpr uint8_t PROFILE_CAVLC_444_INTRA = 44;
constexpr uint8_t PROFILE_HIGH_444_LEGACY = 144;
constexpr size_t NAL_START_CODE_BYTES = 3;
constexpr unsigned int BITS_PER_BYTE = 8;

bool IsExtendedSps(const uint8_t *sps, size_t size)
{
    if (size <= SPS_FIXED_HEADER_BYTES ||
        (sps[0] & (NAL_FORBIDDEN_BIT | NAL_UNIT_TYPE_MASK)) != NAL_SEQUENCE_PARAMETER_SET) {
        return false;
    }
    const uint8_t profile = sps[SPS_PROFILE_OFFSET];
    return profile == PROFILE_HIGH_10 || profile == PROFILE_HIGH_422 ||
        profile == PROFILE_HIGH_444_PREDICTIVE || profile == PROFILE_CAVLC_444_INTRA ||
        profile == PROFILE_HIGH_444_LEGACY;
}

bool HasExtendedAvcConfigSps(const std::vector<uint8_t> &config)
{
    if (config.size() < AVC_CONFIG_SPS_OFFSET) {
        return false;
    }
    const size_t spsCount = config[AVC_CONFIG_SPS_COUNT_OFFSET] & AVC_CONFIG_SPS_COUNT_MASK;
    size_t offset = AVC_CONFIG_SPS_OFFSET;
    bool hasExtendedProfile = false;
    for (size_t index = 0; index < spsCount; ++index) {
        if (config.size() - offset < AVC_CONFIG_LENGTH_BYTES) {
            return false;
        }
        const size_t size = (static_cast<size_t>(config[offset]) << BITS_PER_BYTE) | config[offset + 1];
        offset += AVC_CONFIG_LENGTH_BYTES;
        if (size == 0 || config.size() - offset < size) {
            return false;
        }
        hasExtendedProfile |= IsExtendedSps(config.data() + offset, size);
        offset += size;
    }
    return hasExtendedProfile;
}

bool IsStartCodeAt(const std::vector<uint8_t> &config, size_t offset)
{
    return config[offset] == 0 && config[offset + 1] == 0 && config[offset + NAL_START_CODE_BYTES - 1] == 1;
}

bool HasExtendedAnnexBSps(const std::vector<uint8_t> &config)
{
    size_t start = 0;
    for (size_t offset = 0; offset + NAL_START_CODE_BYTES <= config.size(); ++offset) {
        if (!IsStartCodeAt(config, offset)) {
            continue;
        }
        // 起始码前可有零字节，按下一起始码划定序列参数集范围。
        if (start != 0 && IsExtendedSps(config.data() + start, offset - start)) {
            return true;
        }
        start = offset + NAL_START_CODE_BYTES;
        offset += NAL_START_CODE_BYTES - 1;
    }
    return start != 0 && IsExtendedSps(config.data() + start, config.size() - start);
}
} // 匿名命名空间

bool HasExtendedAvcProfile(const std::vector<uint8_t> &codecConfig)
{
    if (codecConfig.empty()) {
        return false;
    }
    return codecConfig.front() == AVC_CONFIG_VERSION ? HasExtendedAvcConfigSps(codecConfig) :
        HasExtendedAnnexBSps(codecConfig);
}
