/*
 * Copyright (c) 2025 Huawei Device Co., Ltd.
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

// [Start convert_sm2_keypair]
#include "CryptoArchitectureKit/crypto_common.h"
#include "CryptoArchitectureKit/crypto_asym_key.h"
#include "file.h"

OH_Crypto_ErrCode DoAsymSm2Convert()
{
    OH_CryptoAsymKeyGenerator *ctx = nullptr;
    OH_CryptoKeyPair *dupKeyPair = nullptr;
    OH_Crypto_ErrCode ret;

    ret = OH_CryptoAsymKeyGenerator_Create("SM2_256", &ctx);
    if (ret != CRYPTO_SUCCESS) {
        return ret;
    }

    uint8_t sm2PubKeyBlobData[] = {48, 89, 48, 19, 6, 7, 42, 134, 72, 206, 61, 2, 1, 6, 8, 42,
        129, 28, 207, 85, 1, 130, 45, 3, 66, 0, 4, 9, 249, 223, 49, 30,
        84, 33, 161, 80, 221, 125, 22, 30, 75, 197, 198, 114, 23, 159, 173, 24,
        51, 252, 7, 107, 176, 143, 243, 86, 243, 80, 32, 204, 234, 73, 12, 226,
        103, 117, 165, 45, 198, 234, 113, 140, 193, 170, 96, 10, 237, 5, 251, 243,
        94, 8, 74, 102, 50, 246, 7, 45, 169, 173, 19};

    uint8_t sm2PriKeyBlobData[] = {48, 49, 2, 1, 1, 4, 32, 57, 69, 32, 143, 123, 33, 68, 177, 63,
        54, 227, 138, 198, 211, 159, 149, 136, 147, 147, 105, 40, 96, 181, 26, 66,
        251, 129, 239, 77, 247, 197, 184, 160, 10, 6, 8, 42, 129, 28, 207, 85,
        1, 130, 45};
    Crypto_DataBlob pubBlob = {.data = sm2PubKeyBlobData, .len = sizeof(sm2PubKeyBlobData)};
    Crypto_DataBlob priBlob = {.data = sm2PriKeyBlobData, .len = sizeof(sm2PriKeyBlobData)};
    ret = OH_CryptoAsymKeyGenerator_Convert(ctx, CRYPTO_DER, &pubBlob, &priBlob, &dupKeyPair);
    if (ret != CRYPTO_SUCCESS) {
        OH_CryptoAsymKeyGenerator_Destroy(ctx);
        return ret;
    }

    OH_CryptoAsymKeyGenerator_Destroy(ctx);
    OH_CryptoKeyPair_Destroy(dupKeyPair);
    return ret;
}
// [End convert_sm2_keypair]
