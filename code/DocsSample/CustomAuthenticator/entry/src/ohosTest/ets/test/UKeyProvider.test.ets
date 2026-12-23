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

import { describe, beforeAll, afterEach, it, expect, TestType, Size, Level } from '@ohos/hypium';
import { ukey } from '../../../main/ets/ukey/UKeyProvider';
import { ukeySimulator, UKEY_PRESENT_ID, UKEY_PIN } from '../../../main/ets/ukey/UKeySimulator';

const DEFAULT_PRESENT_ID = 'ukey-default';
const DEFAULT_PIN_VALUE = '111111';

function asciiBytes(s: string): Uint8Array {
  const arr = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) {
    arr[i] = s.charCodeAt(i);
  }
  return arr;
}

export default function ukeyProviderTest() {
  describe('ReferenceUKeyProviderTest', () => {
    beforeAll(() => {
      ukeySimulator.initDefaults();
    });

    afterEach(() => {
      AppStorage.setOrCreate(UKEY_PRESENT_ID, DEFAULT_PRESENT_ID);
      AppStorage.setOrCreate(UKEY_PIN, DEFAULT_PIN_VALUE);
    });

    /**
     * @tc.desc onEnrolled binds the present UKey to the template test.
     * @tc.Co-authored-by Agent
     */
    it('onEnrolled_bindsPresentUKey', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: the present UKey id is 'ukey-P'
      AppStorage.setOrCreate(UKEY_PRESENT_ID, 'ukey-P');

      // When: enroll completion records the binding
      ukey.onEnrolled('t-enr-1');

      // Then: the template is bound to the present UKey and selected for auth
      expect(ukeySimulator.getBoundUKeyId('t-enr-1')).assertEqual('ukey-P');
      expect(ukey.getPresentTemplateId(['t-enr-1'])).assertEqual('t-enr-1');
    });

    /**
     * @tc.desc getPresentTemplateId returns the template bound to the present UKey test.
     * @tc.Co-authored-by Agent
     */
    it('getPresentTemplateId_matchingBinding_returnsTemplate',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: present UKey 'ukey-P' bound to 't-match-1'
      AppStorage.setOrCreate(UKEY_PRESENT_ID, 'ukey-P');
      ukeySimulator.setBinding('t-match-1', 'ukey-P');

      // When: query candidates
      const chosen: string | null = ukey.getPresentTemplateId(['t-other', 't-match-1']);

      // Then: the bound template is selected
      expect(chosen).assertEqual('t-match-1');
    });

    /**
     * @tc.desc getPresentTemplateId returns null when no candidate matches test.
     * @tc.Co-authored-by Agent
     */
    it('getPresentTemplateId_noMatch_returnsNull', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: present UKey 'ukey-Q' but candidate bound to 'ukey-P'
      AppStorage.setOrCreate(UKEY_PRESENT_ID, 'ukey-Q');
      ukeySimulator.setBinding('t-nomatch-1', 'ukey-P');

      // When: query candidates
      const chosen: string | null = ukey.getPresentTemplateId(['t-nomatch-1']);

      // Then: no match
      expect(chosen).assertNull();
    });

    /**
     * @tc.desc verifyPasscode with the correct PIN returns true test.
     * @tc.Co-authored-by Agent
     */
    it('verifyPasscode_correct_returnsTrue', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: UKey PIN '123456'
      AppStorage.setOrCreate(UKEY_PIN, '123456');

      // When: verify the matching passcode bytes
      const ok: boolean = ukey.verifyPasscode(asciiBytes('123456'));

      // Then: verification succeeds
      expect(ok).assertTrue();
    });

    /**
     * @tc.desc verifyPasscode with a wrong PIN returns false test.
     * @tc.Co-authored-by Agent
     */
    it('verifyPasscode_wrong_returnsFalse', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: UKey PIN '123456'
      AppStorage.setOrCreate(UKEY_PIN, '123456');

      // When: verify a different passcode
      const ok: boolean = ukey.verifyPasscode(asciiBytes('654321'));

      // Then: verification fails
      expect(ok).assertFalse();
    });

    /**
     * @tc.desc verifyPasscode with a length mismatch returns false test.
     * @tc.Co-authored-by Agent
     */
    it('verifyPasscode_lengthMismatch_returnsFalse', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: UKey PIN '123456'
      AppStorage.setOrCreate(UKEY_PIN, '123456');

      // When: verify a shorter passcode
      const ok: boolean = ukey.verifyPasscode(asciiBytes('123'));

      // Then: verification fails on length
      expect(ok).assertFalse();
    });

    /**
     * @tc.desc shouldRotate returns true when the bound UKey differs from the present one test.
     * @tc.Co-authored-by Agent
     */
    it('shouldRotate_boundDiffersFromPresent_returnsTrue', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: template bound to 'ukey-old' but present UKey is 'ukey-new'
      AppStorage.setOrCreate(UKEY_PRESENT_ID, 'ukey-new');
      ukeySimulator.setBinding('t-rot-1', 'ukey-old');

      // When: evaluate rotation
      const rotate: boolean = ukey.shouldRotate('t-rot-1');

      // Then: rotation is required
      expect(rotate).assertTrue();
    });

    /**
     * @tc.desc shouldRotate returns false when the bound UKey equals the present one test.
     * @tc.Co-authored-by Agent
     */
    it('shouldRotate_boundEqualsPresent_returnsFalse', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: template bound to the present UKey 'ukey-same'
      AppStorage.setOrCreate(UKEY_PRESENT_ID, 'ukey-same');
      ukeySimulator.setBinding('t-rot-2', 'ukey-same');

      // When: evaluate rotation
      const rotate: boolean = ukey.shouldRotate('t-rot-2');

      // Then: no rotation
      expect(rotate).assertFalse();
    });

    /**
     * @tc.desc shouldRotate returns false for an unbound template test.
     * @tc.Co-authored-by Agent
     */
    it('shouldRotate_unbound_returnsFalse', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: an unbound template
      // When: evaluate rotation
      const rotate: boolean = ukey.shouldRotate('t-rot-unbound');

      // Then: no rotation (no old binding to compare)
      expect(rotate).assertFalse();
    });

    /**
     * @tc.desc onRotated rebinds the template to the present UKey and clears rotation test.
     * @tc.Co-authored-by Agent
     */
    it('onRotated_rebindsToPresentAndClearsPending', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: template bound to 'ukey-old' but present UKey is 'ukey-new'
      AppStorage.setOrCreate(UKEY_PRESENT_ID, 'ukey-new');
      ukeySimulator.setBinding('t-rot-3', 'ukey-old');

      // When: rotation completes
      ukey.onRotated('t-rot-3');

      // Then: the binding is updated to the present UKey and no further rotation is needed
      expect(ukeySimulator.getBoundUKeyId('t-rot-3')).assertEqual('ukey-new');
      expect(ukey.shouldRotate('t-rot-3')).assertFalse();
    });
  });
}
