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

import { describe, it, expect, TestType, Size, Level } from '@ohos/hypium';
import { rpc } from '@kit.IPCKit';
import {
  writeByteVectorAsInt32,
  readByteArray,
  writeStringArray,
  readStringArray,
  writeTemplateId,
  readTemplateId,
  writeEncryptedData,
  writeInitOutput,
  readBeginEnrollInput,
  readEndEnrollInput,
  writeEndEnrollOutput,
  readBeginAuthenticateInput,
} from '../../../main/ets/ipc/Codec';
import type { EncryptedData, InitOutput, EndEnrollOutput } from '../../../main/ets/ipc/Types';

export default function ipcCodecTest() {
  describe('IpcCodecTest', () => {
    /**
     * @tc.desc writeByteVectorAsInt32 then readByteArray round-trip preserves bytes test.
     * @tc.Co-authored-by Agent
     */
    it('writeByteVectorAsInt32_thenReadByteArray_roundTrip', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a message sequence with a byte vector [10,20,30]
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      writeByteVectorAsInt32(seq, [10, 20, 30]);

      // When: rewind and read the byte array
      seq.rewindRead(0);
      const result: number[] = readByteArray(seq);

      // Then: the same bytes are recovered
      expect(result.length).assertEqual(3);
      expect(result[0]).assertEqual(10);
      expect(result[2]).assertEqual(30);
      seq.reclaim();
    });

    /**
     * @tc.desc readByteArray with a pre-read length reads exactly that many ints test.
     * @tc.Co-authored-by Agent
     */
    it('readByteArray_withPreReadLen_readsGivenCount', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a wire with count=2 followed by 7 and 8
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      seq.writeInt(2);
      seq.writeInt(7);
      seq.writeInt(8);

      // When: read count explicitly then read that many bytes
      seq.rewindRead(0);
      const count: number = seq.readInt();
      const result: number[] = readByteArray(seq, count);

      // Then: exactly the two values are read
      expect(count).assertEqual(2);
      expect(result.length).assertEqual(2);
      expect(result[0]).assertEqual(7);
      expect(result[1]).assertEqual(8);
      seq.reclaim();
    });

    /**
     * @tc.desc writeStringArray then readStringArray round-trip preserves strings test.
     * @tc.Co-authored-by Agent
     */
    it('writeStringArray_thenReadStringArray_roundTrip', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a string array
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      writeStringArray(seq, ['alpha', 'beta']);

      // When: rewind and read back
      seq.rewindRead(0);
      const result: string[] = readStringArray(seq);

      // Then: the same strings are recovered
      expect(result.length).assertEqual(2);
      expect(result[0]).assertEqual('alpha');
      expect(result[1]).assertEqual('beta');
      seq.reclaim();
    });

    /**
     * @tc.desc writeTemplateId then readTemplateId round-trip preserves a uint64 decimal string test.
     * @tc.Co-authored-by Agent
     */
    it('writeTemplateId_thenReadTemplateId_roundTrip', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the max uint64 value as a decimal string
      const templateId: string = '18446744073709551615';
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      writeTemplateId(seq, templateId);

      // When: rewind and read back
      seq.rewindRead(0);
      const result: string = readTemplateId(seq);

      // Then: the decimal string is preserved exactly
      expect(result).assertEqual(templateId);
      expect(result.length).assertEqual(templateId.length);
      seq.reclaim();
    });

    /**
     * @tc.desc writeEncryptedData then read its three byte vectors round-trip test.
     * @tc.Co-authored-by Agent
     */
    it('writeEncryptedData_thenReadFields_roundTrip', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: an EncryptedData with nonce/tag/ciphertext
      const ed: EncryptedData = { nonce: [1, 2], tag: [3], ciphertext: [4, 5, 6] };
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      writeEncryptedData(seq, ed);

      // When: rewind and read the three byte vectors
      seq.rewindRead(0);
      const nonce: number[] = readByteArray(seq);
      const tag: number[] = readByteArray(seq);
      const ciphertext: number[] = readByteArray(seq);

      // Then: each vector matches
      expect(nonce.length).assertEqual(2);
      expect(nonce[0]).assertEqual(1);
      expect(tag[0]).assertEqual(3);
      expect(ciphertext.length).assertEqual(3);
      expect(ciphertext[2]).assertEqual(6);
      seq.reclaim();
    });

    /**
     * @tc.desc writeInitOutput then read its four vectors and template ids round-trip test.
     * @tc.Co-authored-by Agent
     */
    it('writeInitOutput_thenReadFields_roundTrip', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: an InitOutput with four algorithm vectors and template ids
      const out: InitOutput = {
        asymmetricKeyExchangeAlgorithms: [1],
        asymmetricEncryptionAlgorithms: [2],
        symmetricEncryptionAlgorithms: [3],
        keyDerivationAlgorithms: [4],
        authenticatorTemplateIds: ['t1', 't2'],
      };
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      writeInitOutput(seq, out);

      // When: rewind and read each field
      seq.rewindRead(0);
      const kex: number[] = readByteArray(seq);
      const enc: number[] = readByteArray(seq);
      const sym: number[] = readByteArray(seq);
      const kdf: number[] = readByteArray(seq);
      const ids: string[] = readStringArray(seq);

      // Then: every field matches
      expect(kex[0]).assertEqual(1);
      expect(enc[0]).assertEqual(2);
      expect(sym[0]).assertEqual(3);
      expect(kdf[0]).assertEqual(4);
      expect(ids.length).assertEqual(2);
      expect(ids[1]).assertEqual('t2');
      seq.reclaim();
    });

    /**
     * @tc.desc readBeginEnrollInput parses requestId and algorithm params from wire test.
     * @tc.Co-authored-by Agent
     */
    it('readBeginEnrollInput_fromWire_parsesFields', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: raw wire requestId=7 then four algorithm ints
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      seq.writeInt(7);
      seq.writeInt(1);
      seq.writeInt(2);
      seq.writeInt(3);
      seq.writeInt(4);

      // When: parse BeginEnrollInput
      seq.rewindRead(0);
      const input = readBeginEnrollInput(seq);

      // Then: requestId and algorithm fields are correct
      expect(input.requestId).assertEqual(7);
      expect(input.algorithmParam.asymmetricKeyExchangeAlgorithm).assertEqual(1);
      expect(input.algorithmParam.keyDerivationAlgorithm).assertEqual(4);
      seq.reclaim();
    });

    /**
     * @tc.desc readEndEnrollInput parses all fields from wire test.
     * @tc.Co-authored-by Agent
     */
    it('readEndEnrollInput_fromWire_parsesFields', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: raw wire following the EndEnrollInput field order
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      seq.writeInt(9); // requestId
      seq.writeString('123'); // templateId
      seq.writeInt(5); // userId
      seq.writeInt(2); // userEnrolledTemplateIds count
      seq.writeString('a');
      seq.writeString('b');
      seq.writeInt(1); // salt
      seq.writeInt(11);
      seq.writeInt(1); // publicKey
      seq.writeInt(22);
      seq.writeInt(1); // challenge
      seq.writeInt(33);
      seq.writeInt(1); // encryptedData.nonce
      seq.writeInt(44);
      seq.writeInt(1); // encryptedData.tag
      seq.writeInt(55);
      seq.writeInt(1); // encryptedData.ciphertext
      seq.writeInt(66);

      // When: parse EndEnrollInput
      seq.rewindRead(0);
      const input = readEndEnrollInput(seq);

      // Then: all fields are parsed correctly
      expect(input.requestId).assertEqual(9);
      expect(input.templateId).assertEqual('123');
      expect(input.userId).assertEqual(5);
      expect(input.userEnrolledTemplateIds.length).assertEqual(2);
      expect(input.userEnrolledTemplateIds[1]).assertEqual('b');
      expect(input.salt[0]).assertEqual(11);
      expect(input.publicKey[0]).assertEqual(22);
      expect(input.challenge[0]).assertEqual(33);
      expect(input.encryptedData.nonce[0]).assertEqual(44);
      expect(input.encryptedData.tag[0]).assertEqual(55);
      expect(input.encryptedData.ciphertext[0]).assertEqual(66);
      seq.reclaim();
    });

    /**
     * @tc.desc writeEndEnrollOutput then read resultCode and encrypted data round-trip test.
     * @tc.Co-authored-by Agent
     */
    it('writeEndEnrollOutput_thenReadFields_roundTrip', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: an EndEnrollOutput with resultCode 0 and encrypted data
      const output: EndEnrollOutput = {
        resultCode: 0,
        encryptedData: { nonce: [1], tag: [2], ciphertext: [3] },
      };
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      writeEndEnrollOutput(seq, output);

      // When: rewind and read resultCode plus the three vectors
      seq.rewindRead(0);
      const resultCode: number = seq.readInt();
      const nonce: number[] = readByteArray(seq);
      const tag: number[] = readByteArray(seq);
      const ciphertext: number[] = readByteArray(seq);

      // Then: all fields match
      expect(resultCode).assertEqual(0);
      expect(nonce[0]).assertEqual(1);
      expect(tag[0]).assertEqual(2);
      expect(ciphertext[0]).assertEqual(3);
      seq.reclaim();
    });

    /**
     * @tc.desc readBeginAuthenticateInput parses all fields from wire test.
     * @tc.Co-authored-by Agent
     */
    it('readBeginAuthenticateInput_fromWire_parsesFields', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: raw wire following the BeginAuthenticateInput field order
      const seq: rpc.MessageSequence = rpc.MessageSequence.create();
      seq.writeInt(11); // requestId
      seq.writeInt(1); // algorithmParam x4
      seq.writeInt(1);
      seq.writeInt(1);
      seq.writeInt(1);
      seq.writeInt(5); // userId
      seq.writeInt(1); // salt
      seq.writeInt(9);
      seq.writeInt(1); // challenge
      seq.writeInt(8);

      // When: parse BeginAuthenticateInput
      seq.rewindRead(0);
      const input = readBeginAuthenticateInput(seq);

      // Then: all fields are parsed correctly
      expect(input.requestId).assertEqual(11);
      expect(input.userId).assertEqual(5);
      expect(input.algorithmParam.symmetricEncryptionAlgorithm).assertEqual(1);
      expect(input.salt[0]).assertEqual(9);
      expect(input.challenge[0]).assertEqual(8);
      seq.reclaim();
    });
  });
}
