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
  encodePayload,
  decodePayload,
  encodePayloadField,
  decodePayloadField,
  decodeIntField,
  decodeStringField,
  requireField,
  rejectExtraFields,
} from '../../../main/ets/codec/JsonPayload';

export default function jsonPayloadTest() {
  describe('JsonPayloadTest', () => {
    /**
     * @tc.desc encodePayload then decodePayload round-trip preserves all fields test.
     * @tc.Co-authored-by Agent
     */
    it('encodePayload_thenDecodePayload_roundTripPreservesFields',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a payload with a string and a numeric field
      const payload: Record<string, Object | null> = { 'name': 'alice', 'age': 30 };

      // When: encode then decode
      const encoded: Uint8Array = encodePayload(payload);
      const decoded: Record<string, Object | null> = decodePayload(encoded);

      // Then: fields are preserved exactly
      expect(decoded['name']).assertEqual('alice');
      expect(decoded['age']).assertEqual(30);
      expect(Object.keys(decoded).length).assertEqual(2);
    });

    /**
     * @tc.desc encodePayload empty object produces the two-byte JSON "{}" test.
     * @tc.Co-authored-by Agent
     */
    it('encodePayload_emptyObject_producesEmptyJsonObject', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: an empty payload
      const payload: Record<string, Object | null> = {};

      // When: encode then decode
      const encoded: Uint8Array = encodePayload(payload);
      const decoded: Record<string, Object | null> = decodePayload(encoded);

      // Then: the JSON text is exactly "{}" (2 bytes) and decodes to zero keys
      expect(encoded.length).assertEqual(2);
      expect(Object.keys(decoded).length).assertEqual(0);
    });

    /**
     * @tc.desc encodePayloadField returns padded base64 that decodes back to the same bytes test.
     * @tc.Co-authored-by Agent
     */
    it('encodePayloadField_singleByte_returnsPaddedBase64AndDecodesBack',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a single byte 0x01
      const data: Uint8Array = new Uint8Array([1]);

      // When: base64 encode then decode
      const encoded: string = encodePayloadField(data);
      const decoded: Uint8Array | null = decodePayloadField(encoded);

      // Then: padded base64 and identical bytes
      expect(encoded).assertEqual('AQ==');
      expect(encoded.length % 4).assertEqual(0);
      expect(decoded).not().assertNull();
      const bytes: Uint8Array = decoded as Uint8Array;
      expect(bytes.length).assertEqual(1);
      expect(bytes[0]).assertEqual(1);
    });

    /**
     * @tc.desc decodePayloadField null input returns null test.
     * @tc.Co-authored-by Agent
     */
    it('decodePayloadField_null_returnsNull', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a null field value
      // When: decode the field
      const result: Uint8Array | null = decodePayloadField(null);

      // Then: null is returned
      expect(result).assertNull();
    });

    /**
     * @tc.desc decodePayloadField valid base64 returns the original bytes test.
     * @tc.Co-authored-by Agent
     */
    it('decodePayloadField_validBase64_returnsBytes', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: base64 text for bytes [1,2,3]
      // When: decode the field
      const result: Uint8Array | null = decodePayloadField('AQID');

      // Then: the bytes are recovered
      expect(result).not().assertNull();
      const bytes: Uint8Array = result as Uint8Array;
      expect(bytes.length).assertEqual(3);
      expect(bytes[0]).assertEqual(1);
      expect(bytes[2]).assertEqual(3);
    });

    /**
     * @tc.desc decodeIntField number returns the number and null returns null test.
     * @tc.Co-authored-by Agent
     */
    it('decodeIntField_numberAndNull_returnsExpected', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a numeric field and a null field
      // When: decode both
      const numberValue: number | null = decodeIntField(42);
      const nullValue: number | null = decodeIntField(null);

      // Then: number preserved, null preserved
      expect(numberValue).assertEqual(42);
      expect(nullValue).assertNull();
    });

    /**
     * @tc.desc decodeStringField string returns the string and null returns null test.
     * @tc.Co-authored-by Agent
     */
    it('decodeStringField_stringAndNull_returnsExpected', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a string field and a null field
      // When: decode both
      const stringValue: string | null = decodeStringField('hello');
      const nullValue: string | null = decodeStringField(null);

      // Then: string preserved, null preserved
      expect(stringValue).assertEqual('hello');
      expect(nullValue).assertNull();
    });

    /**
     * @tc.desc requireField present key returns its value test.
     * @tc.Co-authored-by Agent
     */
    it('requireField_presentKey_returnsValue', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a payload containing the required key
      const payload: Record<string, Object | null> = { 'user_id': 7 };

      // When: require the key
      const value: Object = requireField(payload, 'user_id');

      // Then: the stored value is returned
      expect(value).assertEqual(7);
    });

    /**
     * @tc.desc requireField missing key throws with the key name test.
     * @tc.Co-authored-by Agent
     */
    it('requireField_missingKey_throwsError', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a payload without the required key
      const payload: Record<string, Object | null> = { 'other': 1 };
      let message: string = '';

      // When: require a missing key
      try {
        requireField(payload, 'user_id');
      } catch (e) {
        message = (e as Error).message;
      }

      // Then: an error mentioning the missing field is thrown
      expect(message).assertContain('missing required field');
      expect(message).assertContain('user_id');
    });

    /**
     * @tc.desc requireField null value throws test.
     * @tc.Co-authored-by Agent
     */
    it('requireField_nullValue_throwsError', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a payload whose required key is null
      const payload: Record<string, Object | null> = { 'template_id': null };
      let message: string = '';

      // When: require the null-valued key
      try {
        requireField(payload, 'template_id');
      } catch (e) {
        message = (e as Error).message;
      }

      // Then: an error mentioning the missing field is thrown
      expect(message).assertContain('missing required field');
      expect(message).assertContain('template_id');
    });

    /**
     * @tc.desc rejectExtraFields unexpected field throws with the field name test.
     * @tc.Co-authored-by Agent
     */
    it('rejectExtraFields_extraField_throwsError', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a payload with an extra field 'b' not in the allowed list
      const payload: Record<string, Object | null> = { 'a': 1, 'b': 2 };
      let message: string = '';

      // When: reject extra fields against ['a']
      try {
        rejectExtraFields(payload, ['a']);
      } catch (e) {
        message = (e as Error).message;
      }

      // Then: an error naming the unexpected field is thrown
      expect(message).assertContain('unexpected field');
      expect(message).assertContain('b');
    });

    /**
     * @tc.desc rejectExtraFields empty allowed list on non-empty payload throws test.
     * @tc.Co-authored-by Agent
     */
    it('rejectExtraFields_emptyAllowed_nonEmptyPayloadThrows',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a non-empty payload and an empty allowed list
      const payload: Record<string, Object | null> = { 'a': 1 };
      let message: string = '';

      // When: reject extra fields against []
      try {
        rejectExtraFields(payload, []);
      } catch (e) {
        message = (e as Error).message;
      }

      // Then: the first field is reported as unexpected
      expect(message).assertContain('unexpected field');
      expect(message).assertContain('a');
    });
  });
}
