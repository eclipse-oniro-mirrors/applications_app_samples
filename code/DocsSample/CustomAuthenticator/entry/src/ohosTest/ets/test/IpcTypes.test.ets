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
import {
  AsymmetricKeyExchangeAlgorithm,
  KeyDerivationAlgorithm,
  AsymmetricEncryptionAlgorithm,
  SymmetricEncryptionAlgorithm,
  ResultCode,
} from '../../../main/ets/ipc/Types';
import { IpcCode, INTERFACE_DESCRIPTOR, AUTH_CALLBACK_DESCRIPTOR } from '../../../main/ets/ipc/IpcCode';

export default function ipcTypesTest() {
  describe('IpcTypesTest', () => {
    /**
     * @tc.desc algorithm enum members carry the expected numeric codes test.
     * @tc.Co-authored-by Agent
     */
    it('algorithmEnums_haveExpectedValues', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the four algorithm enums
      // When: read their single members
      // Then: all equal 1
      expect(AsymmetricKeyExchangeAlgorithm.ECDH_P256).assertEqual(1);
      expect(KeyDerivationAlgorithm.HKDF_SHA256).assertEqual(1);
      expect(AsymmetricEncryptionAlgorithm.RSA_4096_OAEP_SHA256).assertEqual(1);
      expect(SymmetricEncryptionAlgorithm.AES_256_GCM).assertEqual(1);
    });

    /**
     * @tc.desc ResultCode members carry the expected protocol codes test.
     * @tc.Co-authored-by Agent
     */
    it('resultCode_hasExpectedValues', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the ResultCode enum
      // When: read each member
      // Then: values match the protocol definition
      expect(ResultCode.SUCCESS).assertEqual(0);
      expect(ResultCode.FAIL).assertEqual(1);
      expect(ResultCode.GENERAL_ERROR).assertEqual(2);
      expect(ResultCode.CANCELED).assertEqual(3);
      expect(ResultCode.TIMEOUT).assertEqual(4);
      expect(ResultCode.BUSY).assertEqual(7);
      expect(ResultCode.LOCKED).assertEqual(9);
      expect(ResultCode.NOT_ENROLLED).assertEqual(10);
    });

    /**
     * @tc.desc IpcCode members carry the expected command codes test.
     * @tc.Co-authored-by Agent
     */
    it('ipcCode_hasExpectedCommandValues', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the IpcCode enum
      // When: read each member
      // Then: command codes match the system-side definition
      expect(IpcCode.COMMAND_INIT_AUTHENTICATOR).assertEqual(50000);
      expect(IpcCode.COMMAND_BEGIN_ENROLL).assertEqual(50001);
      expect(IpcCode.COMMAND_END_ENROLL).assertEqual(50002);
      expect(IpcCode.COMMAND_BEGIN_AUTHENTICATE).assertEqual(50003);
      expect(IpcCode.COMMAND_SUBMIT_PASSCODE).assertEqual(50004);
      expect(IpcCode.COMMAND_REMOVE).assertEqual(50005);
      expect(IpcCode.COMMAND_CANCEL).assertEqual(50006);
      expect(IpcCode.COMMAND_ON_ENROLL_RESULT).assertEqual(50010);
      expect(IpcCode.COMMAND_ON_AUTH_RESULT).assertEqual(50011);
      expect(IpcCode.COMMAND_ON_PROMPT).assertEqual(50012);
      expect(IpcCode.COMMAND_ON_AUTH_TIP).assertEqual(50013);
    });

    /**
     * @tc.desc interface descriptors carry the expected strings test.
     * @tc.Co-authored-by Agent
     */
    it('descriptors_haveExpectedValues', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the exported descriptors
      // When: read their values
      // Then: both equal the protocol-defined strings
      expect(INTERFACE_DESCRIPTOR).assertEqual('OHOS.UserIam.CustomAuth.ICustomAuthenticatorV1.ICustomAuthenticator');
      expect(AUTH_CALLBACK_DESCRIPTOR)
        .assertEqual('OHOS.UserIam.CustomAuth.ICustomAuthenticatorV1.ICustomAuthCallback');
    });
  });
}
