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

// [Start cbc_encrypt_decrypt_aes_symkey]
#include "CryptoArchitectureKit/crypto_common.h"
#include "CryptoArchitectureKit/crypto_sym_cipher.h"
#include <cstring>
#include "file.h"

static OH_Crypto_ErrCode GenerateSymKey(OH_CryptoSymKey **keyCtx)
{
    OH_CryptoSymKeyGenerator *genCtx = nullptr;
    // 生成对称密钥
    OH_Crypto_ErrCode ret = OH_CryptoSymKeyGenerator_Create("AES128", &genCtx);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymKeyGenerator_Generate(genCtx, keyCtx);
end:
    OH_CryptoSymKeyGenerator_Destroy(genCtx);
    return ret;
}

static OH_Crypto_ErrCode CreateCipherParams(Crypto_DataBlob &ivBlob, OH_CryptoSymCipherParams **params)
{
    // 设置参数
    OH_Crypto_ErrCode ret = OH_CryptoSymCipherParams_Create(params);
    if (ret != CRYPTO_SUCCESS) {
        return ret;
    }
    ret = OH_CryptoSymCipherParams_SetParam(*params, CRYPTO_IV_DATABLOB, &ivBlob);
    if (ret != CRYPTO_SUCCESS) {
        OH_CryptoSymCipherParams_Destroy(*params);
        *params = nullptr;
    }
    return ret;
}

static OH_Crypto_ErrCode EncryptData(OH_CryptoSymKey *keyCtx, OH_CryptoSymCipherParams *params,
    Crypto_DataBlob &msgBlob, Crypto_DataBlob *outUpdate)
{
    OH_CryptoSymCipher *encCtx = nullptr;
    // 加密
    OH_Crypto_ErrCode ret = OH_CryptoSymCipher_Create("AES128|CBC|PKCS7", &encCtx);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipher_Init(encCtx, CRYPTO_ENCRYPT_MODE, keyCtx, params);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipher_Final(encCtx, &msgBlob, outUpdate);
end:
    OH_CryptoSymCipher_Destroy(encCtx);
    return ret;
}

static OH_Crypto_ErrCode DecryptData(OH_CryptoSymKey *keyCtx, OH_CryptoSymCipherParams *params,
    Crypto_DataBlob &outUpdate, Crypto_DataBlob *decUpdate)
{
    OH_CryptoSymCipher *decCtx = nullptr;
    // 解密
    OH_Crypto_ErrCode ret = OH_CryptoSymCipher_Create("AES128|CBC|PKCS7", &decCtx);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipher_Init(decCtx, CRYPTO_DECRYPT_MODE, keyCtx, params);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipher_Final(decCtx, &outUpdate, decUpdate);
end:
    OH_CryptoSymCipher_Destroy(decCtx);
    return ret;
}

OH_Crypto_ErrCode DoTestAesCbc()
{
    OH_CryptoSymKey *keyCtx = nullptr;
    OH_CryptoSymCipherParams *params = nullptr;
    Crypto_DataBlob outUpdate = {.data = nullptr, .len = 0};
    Crypto_DataBlob decUpdate = {.data = nullptr, .len = 0};
    char *plainText = const_cast<char *>("this is test!");
    Crypto_DataBlob msgBlob = {.data = (uint8_t *)(plainText), .len = strlen(plainText)};
    uint8_t iv[16] = {1, 2, 4, 12, 3, 4, 2, 3, 3, 2, 0, 4, 3, 1, 0, 10};
    Crypto_DataBlob ivBlob = {.data = iv, .len = sizeof(iv)};

    OH_Crypto_ErrCode ret = GenerateSymKey(&keyCtx);
    if (ret == CRYPTO_SUCCESS) {
        ret = CreateCipherParams(ivBlob, &params);
    }
    if (ret == CRYPTO_SUCCESS) {
        ret = EncryptData(keyCtx, params, msgBlob, &outUpdate);
    }
    if (ret == CRYPTO_SUCCESS) {
        ret = DecryptData(keyCtx, params, outUpdate, &decUpdate);
    }

    OH_CryptoSymCipherParams_Destroy(params);
    OH_CryptoSymKey_Destroy(keyCtx);
    OH_Crypto_FreeDataBlob(&outUpdate);
    OH_Crypto_FreeDataBlob(&decUpdate);
    return ret;
}
// [End cbc_encrypt_decrypt_aes_symkey]