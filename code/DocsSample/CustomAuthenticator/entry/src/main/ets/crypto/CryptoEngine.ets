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

import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = '[Sample_CustomAuthenticator]';
const DOMAIN = 0xF811;
const ECC_P256_CURVE = 'NID_X9_62_prime256v1';
const RSA_CIPHER_SPEC = 'RSA4096|PKCS1_OAEP|SHA256|MGF1_SHA256';
const P256_UNCOMPRESSED_LEN = 65;
const P256_COORD_LEN = 32;
const P256_UNCOMPRESSED_PREFIX = 0x04;
const DER_SEQUENCE_TAG = 0x30;
const GCM_NONCE_LEN = 12;
const GCM_TAG_LEN = 16;
const HKDF_MAX_OUTPUT_LEN = 8160; // RFC 5869: 255 * SHA-256 hash length
const HKDF_MAX_PARAM_SIZE = 256;
const RSA_SPKI_MIN_LEN = 400;
const RSA_SPKI_MAX_LEN = 800;

// P-256 (secp256r1 / prime256v1) domain parameters. Cofactor h=1: every point on the curve belongs
// to the prime-order subgroup, so there is no small-subgroup attack — on-curve validation plus a
// non-identity check amounts to full-point validation. cryptoFramework convertPoint/generatePubKey
// do not document a guaranteed on-curve check, so we validate the peer public key explicitly for
// on-curve to satisfy the design requirement and guard against invalid-curve attacks.
const P256_P = (1n << 256n) - (1n << 224n) + (1n << 192n) + (1n << 96n) - 1n;
const P256_B = 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604bn;

function bytesToBigInt(bytes: Uint8Array): bigint {
  let v: bigint = 0n;
  for (let i = 0; i < bytes.length; i++) {
    v = (v << 8n) | BigInt(bytes[i]);
  }
  return v;
}

// Verify that (x, y) satisfies the P-256 curve equation y^2 = x^3 - 3x + b (mod p).
function isOnCurveP256(x: bigint, y: bigint): boolean {
  const lhs = (y * y) % P256_P;
  const xCubed = (x * x % P256_P) * x % P256_P;
  const rhs = (xCubed - (3n * x) % P256_P + P256_B + P256_P) % P256_P;
  return lhs === rhs;
}

export interface EcdhKeyPair {
  pubKey: Uint8Array;   // 65B uncompressed P-256
  privKey: Uint8Array;
  keyPair: cryptoFramework.KeyPair;
}

export interface AeadResult {
  ciphertext: Uint8Array;
  nonce: Uint8Array;
  tag: Uint8Array;
}

export interface RsaKeyPair {
  pubKey: Uint8Array;
  privKey: Uint8Array;
  keyPair: cryptoFramework.KeyPair;
}

export async function generateEcdhKeyPair(): Promise<EcdhKeyPair | null> {
  try {
    const generator = cryptoFramework.createAsyKeyGenerator('ECC256');
    const keyPair = await generator.generateKeyPair();
    const pkX = keyPair.pubKey.getAsyKeySpec(cryptoFramework.AsyKeySpecItem.ECC_PK_X_BN) as bigint;
    const pkY = keyPair.pubKey.getAsyKeySpec(cryptoFramework.AsyKeySpecItem.ECC_PK_Y_BN) as bigint;
    const pubKeyRaw = cryptoFramework.ECCKeyUtil.getEncodedPoint(ECC_P256_CURVE, { x: pkX, y: pkY }, 'UNCOMPRESSED');
    const priEncoded = await keyPair.priKey.getEncoded();
    return {
      pubKey: pubKeyRaw,
      privKey: priEncoded.data,
      keyPair,
    };
  } catch (e) {
    hilog.error(DOMAIN, TAG, `generateEcdhKeyPair failed: ${e}`);
    return null;
  }
}

export async function ecdhSharedSecret(localKeyPair: cryptoFramework.KeyPair,
  peerPubKeyData: Uint8Array): Promise<Uint8Array | null> {
  try {
    // Peer ECDH P-256 public key validation: must be a 65B uncompressed point (0x04 || X || Y),
    // non-identity, and on-curve. P-256 cofactor=1, so the curve has no small subgroup;
    // on-curve plus non-identity is full-point validation.
    if (peerPubKeyData.length !== P256_UNCOMPRESSED_LEN ||
      peerPubKeyData[0] !== P256_UNCOMPRESSED_PREFIX) {
      hilog.error(DOMAIN, TAG,
        `ecdhSharedSecret: invalid P-256 uncompressed point ` +
        `(len=${peerPubKeyData.length}, prefix=0x${(peerPubKeyData[0] ?? 0).toString(16)})`);
      return null;
    }
    let isIdentity: boolean = true;
    for (let i = 1; i < P256_UNCOMPRESSED_LEN; i++) {
      if (peerPubKeyData[i] !== 0) {
        isIdentity = false;
        break;
      }
    }
    if (isIdentity) {
      hilog.error(DOMAIN, TAG, 'ecdhSharedSecret: rejecting identity point');
      return null;
    }
    // on-curve validation: parse X(1..32) and Y(33..64) as big-endian BigInt and verify the curve equation.
    const x: bigint = bytesToBigInt(peerPubKeyData.slice(1, P256_COORD_LEN + 1));
    const y: bigint = bytesToBigInt(peerPubKeyData.slice(P256_COORD_LEN + 1, P256_UNCOMPRESSED_LEN));
    if (!isOnCurveP256(x, y)) {
      hilog.error(DOMAIN, TAG, 'ecdhSharedSecret: rejecting off-curve P-256 point');
      return null;
    }
    const point = cryptoFramework.ECCKeyUtil.convertPoint(ECC_P256_CURVE, peerPubKeyData);
    const eccCommonParamsSpec = cryptoFramework.ECCKeyUtil.genECCCommonParamsSpec(ECC_P256_CURVE);
    const eccPubKeySpec: cryptoFramework.ECCPubKeySpec = {
      algName: 'ECC',
      specType: cryptoFramework.AsyKeySpecType.PUBLIC_KEY_SPEC,
      params: eccCommonParamsSpec,
      pk: point,
    };
    const generatorBySpec = cryptoFramework.createAsyKeyGeneratorBySpec(eccPubKeySpec);
    const peerPubKey = await generatorBySpec.generatePubKey();
    const agreement = cryptoFramework.createKeyAgreement('ECC256');
    const secret = await agreement.generateSecret(localKeyPair.priKey, peerPubKey);
    return secret.data;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `ecdhSharedSecret failed: ${e}`);
    return null;
  }
}

// HKDF-SHA256: RFC 5869 max output = 255 * hashLen (32B) = 8160B. Salt/info are optional per RFC.
// inputKey (IKM) must be non-empty; outLen must be positive and within RFC limit.
export async function hkdfDerive(salt: Uint8Array, info: Uint8Array, inputKey: Uint8Array,
  outLen: number): Promise<Uint8Array | null> {
  // Input key material (IKM) must not be empty per HKDF definition.
  if (!inputKey || inputKey.length === 0) {
    hilog.error(DOMAIN, TAG, 'hkdfDerive: inputKey (IKM) must be non-empty');
    return null;
  }
  // RFC 5869: L <= 255 * HashLen (8160 for SHA256). Also enforce positive.
  if (outLen <= 0 || outLen > HKDF_MAX_OUTPUT_LEN) {
    hilog.error(DOMAIN, TAG, `hkdfDerive: outLen ${outLen} out of range (1-${HKDF_MAX_OUTPUT_LEN})`);
    return null;
  }
  // Defensive bounds: salt/info should be reasonable sizes to prevent misuse/DoS.
  // Empty salt/info are allowed by RFC 5869 (salt defaults to zero hash, info to empty).
  if (salt && salt.length > HKDF_MAX_PARAM_SIZE) {
    hilog.error(DOMAIN, TAG, `hkdfDerive: salt length ${salt.length} exceeds ${HKDF_MAX_PARAM_SIZE}`);
    return null;
  }
  if (info && info.length > HKDF_MAX_PARAM_SIZE) {
    hilog.error(DOMAIN, TAG, `hkdfDerive: info length ${info.length} exceeds ${HKDF_MAX_PARAM_SIZE}`);
    return null;
  }

  try {
    const spec: cryptoFramework.HKDFSpec = {
      algName: 'HKDF',
      salt,
      info,
      key: inputKey,
      keySize: outLen,
    };
    const kdf = cryptoFramework.createKdf('HKDF|SHA256');
    const derived = await kdf.generateSecret(spec);
    return derived.data;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `hkdfDerive failed: ${e}`);
    return null;
  }
}

// AES-256-GCM (12B Nonce, 16B Tag). The sessionKey transport payload must pass an AAD bound to the
// message type; for single-purpose storage-encryption keys, aad is an empty Uint8Array.
export async function aesGcmEncrypt(key: Uint8Array, plaintext: Uint8Array,
  aad: Uint8Array): Promise<AeadResult | null> {
  try {
    const nonce = await generateRandom(GCM_NONCE_LEN);
    if (!nonce) {
      hilog.error(DOMAIN, TAG, 'aesGcmEncrypt: nonce generation failed');
      return null;
    }
    const symGenerator = cryptoFramework.createSymKeyGenerator('AES256');
    const symKey = await symGenerator.convertKey({ data: key });

    const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
    const gcmParams: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec',
      iv: { data: nonce },
      aad: { data: aad },
      authTag: { data: new Uint8Array(GCM_TAG_LEN) },
    };
    await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, gcmParams);
    const encrypted = await cipher.doFinal({ data: plaintext });

    return {
      ciphertext: encrypted.data.slice(0, encrypted.data.length - GCM_TAG_LEN),
      nonce,
      tag: encrypted.data.slice(encrypted.data.length - GCM_TAG_LEN),
    };
  } catch (e) {
    hilog.error(DOMAIN, TAG, `aesGcmEncrypt failed: ${e}`);
    return null;
  }
}

export async function aesGcmDecrypt(key: Uint8Array, nonce: Uint8Array, ciphertext: Uint8Array, tag: Uint8Array,
  aad: Uint8Array): Promise<Uint8Array | null> {
  try {
    const symGenerator = cryptoFramework.createSymKeyGenerator('AES256');
    const symKey = await symGenerator.convertKey({ data: key });

    const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
    const gcmParams: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec',
      iv: { data: nonce },
      aad: { data: aad },
      authTag: { data: tag },
    };
    await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, gcmParams);
    const decrypted = await cipher.doFinal({ data: ciphertext });
    return decrypted.data;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `aesGcmDecrypt failed: ${e}`);
    return null;
  }
}

// RSA-4096 key pair generation. Public key is encoded in DER/SPKI (X.509 SubjectPublicKeyInfo)
// format. The OH cryptoFramework PubKey.getEncoded()
// returns DER-encoded SPKI by default (i2d_RSA_PUBKEY underlying OpenSSL), which is required
// for Model B onPrompt RSA public key transport to SA.
export async function generateRsaKeyPair(): Promise<RsaKeyPair | null> {
  try {
    const generator = cryptoFramework.createAsyKeyGenerator('RSA4096');
    const keyPair = await generator.generateKeyPair();
    const pubEncoded = await keyPair.pubKey.getEncoded();
    const priEncoded = await keyPair.priKey.getEncoded();

    // Runtime validation: DER-encoded SPKI must start with SEQUENCE tag 0x30.
    // RSA-4096 SPKI is approximately 550B; reject clearly invalid sizes.
    const pubKeyData = pubEncoded.data;
    if (pubKeyData.length === 0 || pubKeyData[0] !== DER_SEQUENCE_TAG) {
      hilog.error(DOMAIN, TAG,
        `generateRsaKeyPair: public key not DER/SPKI ` +
        `(first byte=0x${pubKeyData.length > 0 ? pubKeyData[0].toString(16) : 'empty'}, ` +
        `len=${pubKeyData.length})`);
      return null;
    }
    // Reasonable size check: RSA-4096 SPKI should be ~500-600B. Reject if obviously malformed.
    if (pubKeyData.length < RSA_SPKI_MIN_LEN || pubKeyData.length > RSA_SPKI_MAX_LEN) {
      hilog.error(DOMAIN, TAG,
        `generateRsaKeyPair: RSA-4096 SPKI size ${pubKeyData.length}B out of expected range ` +
        `(${RSA_SPKI_MIN_LEN}-${RSA_SPKI_MAX_LEN}B)`);
      return null;
    }

    return {
      pubKey: pubKeyData,
      privKey: priEncoded.data,
      keyPair,
    };
  } catch (e) {
    hilog.error(DOMAIN, TAG, `generateRsaKeyPair failed: ${e}`);
    return null;
  }
}

export async function rsaOaepDecrypt(privKey: cryptoFramework.PriKey,
  ciphertext: Uint8Array): Promise<Uint8Array | null> {
  try {
    hilog.info(DOMAIN, TAG, `rsaOaepDecrypt: spec=${RSA_CIPHER_SPEC}, ctLen=${ciphertext.length}`);
    const cipher = cryptoFramework.createCipher(RSA_CIPHER_SPEC);
    hilog.info(DOMAIN, TAG, `rsaOaepDecrypt: cipher created OK`);
    await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, privKey, null);
    hilog.info(DOMAIN, TAG, `rsaOaepDecrypt: init OK, decrypting...`);
    const decrypted = await cipher.doFinal({ data: ciphertext });
    hilog.info(DOMAIN, TAG, `rsaOaepDecrypt: success, ptLen=${decrypted.data.length}`);
    return decrypted.data;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `rsaOaepDecrypt FAILED at step: ${e}`);
    return null;
  }
}

// Returns null on failure (not an empty array) so callers distinguish a CSPRNG failure from a
// zero-length result and short-circuit to a clean error, instead of feeding an empty buffer into
// crypto (empty nonce/secret would silently corrupt AEAD). All callers null-check the result.
export async function generateRandom(len: number): Promise<Uint8Array | null> {
  try {
    const random = cryptoFramework.createRandom();
    const result = await random.generateRandom(len);
    return result.data;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `generateRandom failed: ${e}`);
    return null;
  }
}
