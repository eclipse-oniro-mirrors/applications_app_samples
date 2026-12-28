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

// [Start specify_pem_string_convert_rsa_keypair]
#include "CryptoArchitectureKit/crypto_common.h"
#include "CryptoArchitectureKit/crypto_asym_key.h"
#include <string>
#include "file.h"

OH_Crypto_ErrCode DoTestPemDataConvertAsymKey()
{
    OH_CryptoAsymKeyGenerator *ctx = nullptr;
    OH_Crypto_ErrCode ret;

    ret = OH_CryptoAsymKeyGenerator_Create("RSA1024", &ctx);
    if (ret != CRYPTO_SUCCESS) {
        return ret;
    }

    std::string rsaPubKeyPemStr =
        "-----BEGIN PUBLIC KEY-----\n"
        "MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDruJf3gtiMu0B824mMuDWJ2Gmc\n"
        "jYmlHlDoN2AuF+3Fe3kb8L4Ob+2sQyovpOL4053VwoNttSmt2X/8eX4agjcEhmhJ\n"
        "BYRb1pLoQGNXId6bnwk71JAut1NZ3L2UDbAFi5zmjxCYTyQIcCiuI1NSOYlXe9dj\n"
        "x0KDlh+POPwCSSlGnwIDAQAB\n"
        "-----END PUBLIC KEY-----\n";

    OH_CryptoKeyPair *dupKeyPair = nullptr;
    Crypto_DataBlob pubBlob = {.data = reinterpret_cast<uint8_t *>(const_cast<char *>(rsaPubKeyPemStr.c_str())),
        .len = rsaPubKeyPemStr.size()};
    ret = OH_CryptoAsymKeyGenerator_Convert(ctx, CRYPTO_PEM, &pubBlob, nullptr, &dupKeyPair);
    if (ret != CRYPTO_SUCCESS) {
        OH_CryptoAsymKeyGenerator_Destroy(ctx);
        return ret;
    }

    OH_CryptoPubKey *pubKey1 = OH_CryptoKeyPair_GetPubKey(dupKeyPair);
    Crypto_DataBlob retBlob = {.data = nullptr, .len = 0};
    ret = OH_CryptoPubKey_Encode(pubKey1, CRYPTO_PEM, "PKCS1", &retBlob);
    if (ret != CRYPTO_SUCCESS) {
        OH_CryptoAsymKeyGenerator_Destroy(ctx);
        OH_CryptoKeyPair_Destroy(dupKeyPair);
        return ret;
    }
    OH_Crypto_FreeDataBlob(&retBlob);
    OH_CryptoAsymKeyGenerator_Destroy(ctx);
    OH_CryptoKeyPair_Destroy(dupKeyPair);
    return ret;
}
// [End specify_pem_string_convert_rsa_keypair]
