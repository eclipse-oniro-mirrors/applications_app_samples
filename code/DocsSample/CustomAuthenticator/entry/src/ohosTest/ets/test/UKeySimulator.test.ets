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
import { ukeySimulator, UKEY_PRESENT_ID, UKEY_PIN } from '../../../main/ets/ukey/UKeySimulator';

const DEFAULT_PRESENT_ID = 'ukey-default';
const DEFAULT_PIN_VALUE = '111111';

export default function ukeySimulatorTest() {
  describe('UKeySimulatorTest', () => {
    beforeAll(() => {
      ukeySimulator.initDefaults();
    });

    afterEach(() => {
      // Restore the simulated UKey hardware state shared through AppStorage
      AppStorage.setOrCreate(UKEY_PRESENT_ID, DEFAULT_PRESENT_ID);
      AppStorage.setOrCreate(UKEY_PIN, DEFAULT_PIN_VALUE);
    });

    /**
     * @tc.desc initDefaults sets the default present id and PIN test.
     * @tc.Co-authored-by Agent
     */
    it('initDefaults_setsDefaultPresentIdAndPin', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: defaults initialized
      // When: read present id and PIN
      ukeySimulator.initDefaults();

      // Then: default values are exposed
      expect(ukeySimulator.currentUKeyId()).assertEqual(DEFAULT_PRESENT_ID);
      expect(ukeySimulator.getUKeyPin()).assertEqual(DEFAULT_PIN_VALUE);
    });

    /**
     * @tc.desc currentUKeyId returns the overridden present id test.
     * @tc.Co-authored-by Agent
     */
    it('currentUKeyId_whenOverridden_returnsOverriddenValue', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: present id overridden to 'ukey-A'
      AppStorage.setOrCreate(UKEY_PRESENT_ID, 'ukey-A');

      // When: read the present id
      const present: string = ukeySimulator.currentUKeyId();

      // Then: the overridden value is returned
      expect(present).assertEqual('ukey-A');
    });

    /**
     * @tc.desc getBoundUKeyId for an unbound template returns null test.
     * @tc.Co-authored-by Agent
     */
    it('getBoundUKeyId_unboundTemplate_returnsNull', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a template id that was never bound
      // When: read its binding
      const bound: string | null = ukeySimulator.getBoundUKeyId('t-unbound-1');

      // Then: null is returned
      expect(bound).assertNull();
    });

    /**
     * @tc.desc setBinding then getBoundUKeyId returns the bound id test.
     * @tc.Co-authored-by Agent
     */
    it('setBinding_thenGetBoundUKeyId_returnsBoundId', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a binding written for a template
      ukeySimulator.setBinding('t-bind-1', 'ukey-X');

      // When: read the binding
      const bound: string | null = ukeySimulator.getBoundUKeyId('t-bind-1');

      // Then: the stored id is returned
      expect(bound).assertEqual('ukey-X');
    });

    /**
     * @tc.desc getUKeyPin returns the overridden PIN test.
     * @tc.Co-authored-by Agent
     */
    it('getUKeyPin_whenOverridden_returnsOverriddenValue', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: PIN overridden to '222222'
      AppStorage.setOrCreate(UKEY_PIN, '222222');

      // When: read the PIN
      const pin: string = ukeySimulator.getUKeyPin();

      // Then: the overridden value is returned
      expect(pin).assertEqual('222222');
    });

    /**
     * @tc.desc markRotate rewrites a bound template to the new-UKey sentinel test.
     * @tc.Co-authored-by Agent
     */
    it('markRotate_boundTemplate_rewritesToNewSentinel', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a template bound to 'ukey-old'
      ukeySimulator.setBinding('t-rot-1', 'ukey-old');

      // When: simulate rotation
      ukeySimulator.markRotate('t-rot-1');

      // Then: the binding is rewritten to the ':new' sentinel
      const bound: string | null = ukeySimulator.getBoundUKeyId('t-rot-1');
      expect(bound).assertEqual('ukey-old:new');
      expect(bound).assertContain(':new');
    });

    /**
     * @tc.desc markRotate on an unbound template is a no-op test.
     * @tc.Co-authored-by Agent
     */
    it('markRotate_unboundTemplate_noOp', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: an unbound template id
      // When: simulate rotation
      ukeySimulator.markRotate('t-rot-unbound');

      // Then: no binding is created
      expect(ukeySimulator.getBoundUKeyId('t-rot-unbound')).assertNull();
    });

    /**
     * @tc.desc clearRotate after markRotate restores the original binding test.
     * @tc.Co-authored-by Agent
     */
    it('clearRotate_afterMarkRotate_restoresOriginalBinding', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a template marked for rotation
      ukeySimulator.setBinding('t-rot-2', 'ukey-orig');
      ukeySimulator.markRotate('t-rot-2');

      // When: undo the rotation simulation
      ukeySimulator.clearRotate('t-rot-2');

      // Then: the original binding is restored
      expect(ukeySimulator.getBoundUKeyId('t-rot-2')).assertEqual('ukey-orig');
    });

    /**
     * @tc.desc clearRotate without a prior markRotate keeps the binding test.
     * @tc.Co-authored-by Agent
     */
    it('clearRotate_withoutMarkRotate_keepsBinding', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a bound template with no pending rotation
      ukeySimulator.setBinding('t-rot-3', 'ukey-keep');

      // When: clear rotation (no pending original)
      ukeySimulator.clearRotate('t-rot-3');

      // Then: the binding is unchanged
      expect(ukeySimulator.getBoundUKeyId('t-rot-3')).assertEqual('ukey-keep');
    });

    /**
     * @tc.desc clearPending after markRotate prevents clearRotate from restoring test.
     * @tc.Co-authored-by Agent
     */
    it('clearPending_afterMarkRotate_preventsRestore', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a template marked for rotation, then its pending original cleared
      ukeySimulator.setBinding('t-pend-1', 'ukey-p');
      ukeySimulator.markRotate('t-pend-1');
      ukeySimulator.clearPending('t-pend-1');

      // When: attempt to undo the rotation
      ukeySimulator.clearRotate('t-pend-1');

      // Then: the sentinel binding remains (nothing to restore)
      expect(ukeySimulator.getBoundUKeyId('t-pend-1')).assertEqual('ukey-p:new');
    });
  });
}
