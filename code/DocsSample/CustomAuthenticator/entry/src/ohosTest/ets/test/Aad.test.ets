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
  asciiToBytes,
  AAD_END_ENROLL_INPUT,
  AAD_END_ENROLL_OUTPUT,
  AAD_ON_PROMPT,
  AAD_ON_AUTH_RESULT,
} from '../../../main/ets/service/Aad';

export default function aadTest() {
  describe('AadTest', () => {
    /**
     * @tc.desc asciiToBytes converts an ASCII string to its char codes test.
     * @tc.Co-authored-by Agent
     */
    it('asciiToBytes_asciiString_returnsCharCodes', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the ASCII string "AB"
      // When: convert to bytes
      const bytes: Uint8Array = asciiToBytes('AB');

      // Then: each byte equals the char code
      expect(bytes.length).assertEqual(2);
      expect(bytes[0]).assertEqual(65);
      expect(bytes[1]).assertEqual(66);
    });

    /**
     * @tc.desc asciiToBytes empty string returns an empty array test.
     * @tc.Co-authored-by Agent
     */
    it('asciiToBytes_emptyString_returnsEmptyArray', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: an empty string
      // When: convert to bytes
      const bytes: Uint8Array = asciiToBytes('');

      // Then: the result is empty
      expect(bytes.length).assertEqual(0);
    });

    /**
     * @tc.desc asciiToBytes non-ASCII character returns an empty array test.
     * @tc.Co-authored-by Agent
     */
    it('asciiToBytes_nonAscii_returnsEmptyArray', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a string containing a non-ASCII character (char code 233)
      // When: convert to bytes
      const bytes: Uint8Array = asciiToBytes('\u00e9');

      // Then: fail-fast returns an empty array
      expect(bytes.length).assertEqual(0);
    });

    /**
     * @tc.desc AAD constants carry the expected custom_auth.<type> values test.
     * @tc.Co-authored-by Agent
     */
    it('aadConstants_haveExpectedValues', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the exported AAD constants
      // When: read their values
      // Then: each equals the protocol-defined string
      expect(AAD_END_ENROLL_INPUT).assertEqual('custom_auth.end_enroll_input');
      expect(AAD_END_ENROLL_OUTPUT).assertEqual('custom_auth.end_enroll_output');
      expect(AAD_ON_PROMPT).assertEqual('custom_auth.on_prompt');
      expect(AAD_ON_AUTH_RESULT).assertEqual('custom_auth.on_auth_result');
    });

    /**
     * @tc.desc asciiToBytes of an AAD constant yields its length and leading char code test.
     * @tc.Co-authored-by Agent
     */
    it('asciiToBytes_aadConstant_matchesLengthAndFirstChar', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the onPrompt AAD constant
      // When: convert to bytes
      const bytes: Uint8Array = asciiToBytes(AAD_ON_PROMPT);

      // Then: length matches the string and the first byte is 'c' (99)
      expect(bytes.length).assertEqual(AAD_ON_PROMPT.length);
      expect(bytes[0]).assertEqual(99);
    });
  });
}
