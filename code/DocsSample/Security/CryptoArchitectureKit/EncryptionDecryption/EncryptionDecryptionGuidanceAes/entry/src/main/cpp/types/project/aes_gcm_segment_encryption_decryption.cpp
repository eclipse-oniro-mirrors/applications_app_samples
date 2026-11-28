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

// [Start gcm_seg_encrypt_decrypt_aes_symkey]
#include <cstring>
#include "CryptoArchitectureKit/crypto_common.h"
#include "CryptoArchitectureKit/crypto_sym_cipher.h"
#include "file.h"

#define OH_CRYPTO_GCM_TAG_LEN 16
#define OH_CRYPTO_MAX_TEST_DATA_LEN 128

// 参数赋值函数
static OH_Crypto_ErrCode DoAesGcmSegSetParams(Crypto_DataBlob *ivBlob, Crypto_DataBlob *aadBlob,
    Crypto_DataBlob *tagInit, OH_CryptoSymCipherParams **params)
{
    OH_Crypto_ErrCode ret = OH_CryptoSymCipherParams_Create(params);
    if (ret != CRYPTO_SUCCESS) {
        return ret;
    }
    ret = OH_CryptoSymCipherParams_SetParam(*params, CRYPTO_IV_DATABLOB, ivBlob);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipherParams_SetParam(*params, CRYPTO_AAD_DATABLOB, aadBlob);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipherParams_SetParam(*params, CRYPTO_TAG_DATABLOB, tagInit);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    return ret;

end:
    OH_CryptoSymCipherParams_Destroy(*params);
    *params = nullptr;
    return ret;
}

// 拷贝密文分段函数
static OH_Crypto_ErrCode DoAesGcmSegCopy(uint8_t *cipherText, int32_t *cipherLen, Crypto_DataBlob *outUpdate)
{
    memcpy(&cipherText[*cipherLen], outUpdate->data, outUpdate->len);
    *cipherLen += outUpdate->len;
    OH_Crypto_FreeDataBlob(outUpdate);
    return CRYPTO_SUCCESS;
}

// 分段加密函数
static OH_Crypto_ErrCode DoAesGcmSegEncrypt(OH_CryptoSymKey *keyCtx, OH_CryptoSymCipherParams *params,
    Crypto_DataBlob *msgBlob, uint8_t *cipherText, int32_t *cipherLen, Crypto_DataBlob *tag)
{
    OH_CryptoSymCipher *encCtx = nullptr;
    Crypto_DataBlob outUpdate = {.data = nullptr, .len = 0};
    int blockSize = 20;
    int totalLen = static_cast<int>(msgBlob->len);
    int cnt = totalLen / blockSize;
    int rem = totalLen % blockSize;

    OH_Crypto_ErrCode ret = OH_CryptoSymCipher_Create("AES128|GCM|PKCS7", &encCtx);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipher_Init(encCtx, CRYPTO_ENCRYPT_MODE, keyCtx, params);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    for (int i = 0; i < cnt; i++) {
        msgBlob->len = blockSize;
        ret = OH_CryptoSymCipher_Update(encCtx, msgBlob, &outUpdate);
        if (ret != CRYPTO_SUCCESS) {
            goto end;
        }
        msgBlob->data += blockSize;
        ret = DoAesGcmSegCopy(cipherText, cipherLen, &outUpdate);
        if (ret != CRYPTO_SUCCESS) {
            goto end;
        }
    }
    if (rem > 0) {
        msgBlob->len = rem;
        ret = OH_CryptoSymCipher_Update(encCtx, msgBlob, &outUpdate);
        if (ret != CRYPTO_SUCCESS) {
            goto end;
        }
        ret = DoAesGcmSegCopy(cipherText, cipherLen, &outUpdate);
        if (ret != CRYPTO_SUCCESS) {
            goto end;
        }
    }
    ret = OH_CryptoSymCipher_Final(encCtx, nullptr, tag);

end:
    OH_Crypto_FreeDataBlob(&outUpdate);
    OH_CryptoSymCipher_Destroy(encCtx);
    return ret;
}

// 解密函数
static OH_Crypto_ErrCode DoAesGcmSegDecrypt(OH_CryptoSymKey *keyCtx, OH_CryptoSymCipherParams *params,
    Crypto_DataBlob *tag, Crypto_DataBlob *cipherBlob, Crypto_DataBlob *decUpdate)
{
    OH_CryptoSymCipher *decCtx = nullptr;
    OH_Crypto_ErrCode ret = OH_CryptoSymCipherParams_SetParam(params, CRYPTO_TAG_DATABLOB, tag);
    if (ret != CRYPTO_SUCCESS) {
        return ret;
    }
    ret = OH_CryptoSymCipher_Create("AES128|GCM|PKCS7", &decCtx);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipher_Init(decCtx, CRYPTO_DECRYPT_MODE, keyCtx, params);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymCipher_Final(decCtx, cipherBlob, decUpdate);

end:
    OH_CryptoSymCipher_Destroy(decCtx);
    return ret;
}

OH_Crypto_ErrCode DoTestAesGcmSeg()
{
    OH_CryptoSymKeyGenerator *genCtx = nullptr;
    OH_CryptoSymKey *keyCtx = nullptr;
    OH_CryptoSymCipherParams *params = nullptr;
    Crypto_DataBlob tag = {.data = nullptr, .len = 0};
    Crypto_DataBlob decUpdate = {.data = nullptr, .len = 0};

    uint8_t aad[8] = {1, 2, 3, 4, 5, 6, 7, 8};
    uint8_t tagArr[16] = {0};
    uint8_t iv[12] = {1, 2, 4, 12, 3, 4, 2, 3, 3, 2, 0, 4};
    Crypto_DataBlob ivBlob = {.data = iv, .len = sizeof(iv)};
    Crypto_DataBlob aadBlob = {.data = aad, .len = sizeof(aad)};
    Crypto_DataBlob tagInit = {.data = tagArr, .len = sizeof(tagArr)};
    char *plainText = const_cast<char *>("aaaaa.....bbbbb.....ccccc.....ddddd.....eee");
    Crypto_DataBlob msgBlob = {.data = (uint8_t *)(plainText), .len = strlen(plainText)};
    int32_t cipherLen = 0;
    uint8_t cipherText[OH_CRYPTO_MAX_TEST_DATA_LEN] = {0};
    Crypto_DataBlob cipherBlob;

    // 生成密钥
    OH_Crypto_ErrCode ret = OH_CryptoSymKeyGenerator_Create("AES128", &genCtx);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }
    ret = OH_CryptoSymKeyGenerator_Generate(genCtx, &keyCtx);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }

    // 设置参数
    ret = DoAesGcmSegSetParams(&ivBlob, &aadBlob, &tagInit, &params);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }

    // 分段加密
    ret = DoAesGcmSegEncrypt(keyCtx, params, &msgBlob, cipherText, &cipherLen, &tag);
    if (ret != CRYPTO_SUCCESS) {
        goto end;
    }

    // 解密
    cipherBlob = {.data = reinterpret_cast<uint8_t *>(cipherText), .len = (size_t)cipherLen};
    ret = DoAesGcmSegDecrypt(keyCtx, params, &tag, &cipherBlob, &decUpdate);

end:
    OH_CryptoSymCipherParams_Destroy(params);
    OH_CryptoSymKeyGenerator_Destroy(genCtx);
    OH_CryptoSymKey_Destroy(keyCtx);
    OH_Crypto_FreeDataBlob(&tag);
    OH_Crypto_FreeDataBlob(&decUpdate);
    return ret;
}
// [End gcm_seg_encrypt_decrypt_aes_symkey]