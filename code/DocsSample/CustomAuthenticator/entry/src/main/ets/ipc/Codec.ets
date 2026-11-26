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

import { rpc } from '@kit.IPCKit';
import type {
  EncryptedData,
  AlgorithmParam,
  InitOutput,
  BeginEnrollInput,
  EndEnrollInput,
  EndEnrollOutput,
  BeginAuthenticateInput,
} from './Types';

// Byte arrays and int32 arrays are both laid out as int32(count) + N x int32, matching the
// system-side IPC byte-array wire format.
export function writeByteVectorAsInt32(data: rpc.MessageSequence, arr: number[]): void {
  data.writeInt(arr.length);
  for (const byte of arr) {
    data.writeInt(byte);
  }
}

/**
 * Read a byte[] (laid out as int32(count) + N x int32(byte)). Two calling conventions:
 *  - Without preReadLen: readInt() to get count internally, then loop readInt count times.
 *  - With preReadLen: the caller has already done readInt() to get count (to avoid a double
 *    read), so loop readInt for the given length directly.
 *
 * Note: CustomAuthStub.handleSubmitPasscode must do readInt() itself to get passcodeCount, and
 * short-circuit to return [] when count=0 instead of going through this function's array path.
 * Reason: when count=0 the CS only wrote int32(0) with no subsequent payload; although this
 * function loops 0 times for count=0 and reads nothing, callers that need to distinguish the
 * "empty payload" vs "absent" semantics should read count explicitly and short-circuit --
 * handleSubmitPasscode uses this to avoid any further NAPI assertion/conversion on the empty array.
 */
export function readByteArray(data: rpc.MessageSequence, preReadLen?: number): number[] {
  const len = preReadLen !== undefined ? preReadLen : data.readInt();
  const result: number[] = [];
  for (let i = 0; i < len; i++) {
    result.push(data.readInt());
  }
  return result;
}

// String array: int32(count) + N x string. Used for fields such as userEnrolledTemplateIds.
export function writeStringArray(data: rpc.MessageSequence, arr: string[]): void {
  data.writeInt(arr.length);
  for (const s of arr) {
    data.writeString(s);
  }
}

export function readStringArray(data: rpc.MessageSequence): string[] {
  const len = data.readInt();
  const result: string[] = [];
  for (let i = 0; i < len; i++) {
    result.push(data.readString());
  }
  return result;
}

/**
 * Write templateId (uint64).
 *
 * The field is a uint64 (unsigned long long); OHOS JS cannot represent a uint64 larger than 2^53 exactly,
 * and writeLong/readLong would lose precision. Here it is serialized as a decimal string (writeString);
 * the SA side must use ReadString and then parse it into a uint64_t.
 */
export function writeTemplateId(data: rpc.MessageSequence, templateId: string): void {
  data.writeString(templateId);
}

export function readTemplateId(data: rpc.MessageSequence): string {
  return data.readString();
}

export function writeEncryptedData(data: rpc.MessageSequence, ed: EncryptedData): void {
  try {
    writeByteVectorAsInt32(data, ed.nonce);
    writeByteVectorAsInt32(data, ed.tag);
    writeByteVectorAsInt32(data, ed.ciphertext);
  } catch (e) {
    throw new Error(`writeEncryptedData failed: ${e}`);
  }
}

function readEncryptedData(data: rpc.MessageSequence): EncryptedData {
  return {
    nonce: readByteArray(data),
    tag: readByteArray(data),
    ciphertext: readByteArray(data),
  };
}

function readRawAlgorithmParam(data: rpc.MessageSequence): AlgorithmParam {
  try {
    return {
      // Each field is a byte (unsigned char), but the SA-side WriteAlgoParam writes all four fields as
      // WriteInt32 (widening uint8 -> int32); readInt here aligns with that (int32 x 4).
      // Field order (AlgorithmParam): asymKeyExchange -> asymEnc -> symEnc -> keyDerivation.
      asymmetricKeyExchangeAlgorithm: data.readInt(),
      asymmetricEncryptionAlgorithm: data.readInt(),
      symmetricEncryptionAlgorithm: data.readInt(),
      keyDerivationAlgorithm: data.readInt(),
    };
  } catch (e) {
    throw new Error(`readAlgorithmParam failed: ${e}`);
  }
}

// initAuthenticator return value InitOutput: 4 algorithm byte arrays + authenticatorTemplateIds (string[]).
export function writeInitOutput(data: rpc.MessageSequence, out: InitOutput): void {
  try {
    writeByteVectorAsInt32(data, out.asymmetricKeyExchangeAlgorithms);
    writeByteVectorAsInt32(data, out.asymmetricEncryptionAlgorithms);
    writeByteVectorAsInt32(data, out.symmetricEncryptionAlgorithms);
    writeByteVectorAsInt32(data, out.keyDerivationAlgorithms);
    writeStringArray(data, out.authenticatorTemplateIds);
  } catch (e) {
    throw new Error(`writeInitOutput failed: ${e}`);
  }
}

export function readBeginEnrollInput(data: rpc.MessageSequence): BeginEnrollInput {
  try {
    const requestId = data.readInt();
    const algorithmParam = readRawAlgorithmParam(data);
    return { requestId, algorithmParam };
  } catch (e) {
    throw new Error(`readBeginEnrollInput failed: ${e}`);
  }
}

/**
 * EndEnrollInput field order (matching the SA-side write order):
 * requestId(int) -> templateId(string) -> userId(int) -> userEnrolledTemplateIds(string[])
 * -> salt(byte[]) -> publicKey(byte[]) -> challenge(byte[]) -> encryptedData.
 */
export function readEndEnrollInput(data: rpc.MessageSequence): EndEnrollInput {
  try {
    return {
      requestId: data.readInt(),
      templateId: readTemplateId(data),
      userId: data.readInt(),
      userEnrolledTemplateIds: readStringArray(data),
      salt: readByteArray(data),
      publicKey: readByteArray(data),
      challenge: readByteArray(data),
      encryptedData: readEncryptedData(data),
    };
  } catch (e) {
    throw new Error(`readEndEnrollInput failed: ${e}`);
  }
}

export function writeEndEnrollOutput(data: rpc.MessageSequence, output: EndEnrollOutput): void {
  try {
    data.writeInt(output.resultCode);
    writeByteVectorAsInt32(data, output.encryptedData.nonce);
    writeByteVectorAsInt32(data, output.encryptedData.tag);
    writeByteVectorAsInt32(data, output.encryptedData.ciphertext);
  } catch (e) {
    throw new Error(`writeEndEnrollOutput failed: ${e}`);
  }
}

export function readBeginAuthenticateInput(data: rpc.MessageSequence): BeginAuthenticateInput {
  try {
    return {
      requestId: data.readInt(),
      algorithmParam: readRawAlgorithmParam(data),
      userId: data.readInt(),
      salt: readByteArray(data),
      challenge: readByteArray(data),
    };
  } catch (e) {
    throw new Error(`readBeginAuthenticateInput failed: ${e}`);
  }
}
