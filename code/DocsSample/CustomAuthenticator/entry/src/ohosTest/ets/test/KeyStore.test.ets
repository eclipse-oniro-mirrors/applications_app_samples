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

import { describe, afterEach, it, expect, TestType, Size, Level } from '@ohos/hypium';
import {
  storeKeys,
  loadKeys,
  deleteKeys,
  aliasExists,
  updateAuthSecretAndSeq,
  listAllTemplateIds,
  reconcile,
} from '../../../main/ets/store/KeyStore';
import type { KeyMaterial } from '../../../main/ets/store/KeyStore';

// Template ids created by a test; cleaned up in afterEach to keep the sandbox isolated.
let createdIds: string[] = [];

function makeKey(fill: number): Uint8Array {
  const arr = new Uint8Array(32);
  arr.fill(fill);
  return arr;
}

function trackId(id: string): string {
  createdIds.push(id);
  return id;
}

export default function keyStoreTest() {
  describe('KeyStoreTest', () => {
    afterEach(() => {
      for (const id of createdIds) {
        deleteKeys(id);
      }
      createdIds = [];
    });

    /**
     * @tc.desc storeKeys then loadKeys returns the stored key material with seq=1 test.
     * @tc.Co-authored-by Agent
     */
    it('storeKeys_thenLoadKeys_returnsStoredMaterial', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a fresh template id
      const id: string = trackId('900001');

      // When: store then load
      const stored: boolean = storeKeys(id, makeKey(1), makeKey(2));
      const material: KeyMaterial | null = loadKeys(id);

      // Then: the material is recovered with initial seq=1
      expect(stored).assertTrue();
      expect(material).not().assertNull();
      const m: KeyMaterial = material as KeyMaterial;
      expect(m.sharedKey.length).assertEqual(32);
      expect(m.sharedKey[0]).assertEqual(1);
      expect(m.authenticatorSecret[0]).assertEqual(2);
      expect(m.authenticatorSecretSeq).assertEqual(1);
    });

    /**
     * @tc.desc storeKeys twice overwrites the existing secret and keeps seq=1 test.
     * @tc.Co-authored-by Agent
     */
    it('storeKeys_twice_updatesExistingSecret', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a template stored once
      const id: string = trackId('900002');
      storeKeys(id, makeKey(1), makeKey(2));

      // When: store again with different material
      storeKeys(id, makeKey(3), makeKey(4));
      const material: KeyMaterial | null = loadKeys(id);

      // Then: the latest material is present and seq stays 1
      expect(material).not().assertNull();
      const m: KeyMaterial = material as KeyMaterial;
      expect(m.sharedKey[0]).assertEqual(3);
      expect(m.authenticatorSecret[0]).assertEqual(4);
      expect(m.authenticatorSecretSeq).assertEqual(1);
    });

    /**
     * @tc.desc loadKeys for an absent template returns null test.
     * @tc.Co-authored-by Agent
     */
    it('loadKeys_absent_returnsNull', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a template id that was never stored
      // When: load it
      const material: KeyMaterial | null = loadKeys('999999');

      // Then: null is returned
      expect(material).assertNull();
    });

    /**
     * @tc.desc deleteKeys removes the record so aliasExists becomes false test.
     * @tc.Co-authored-by Agent
     */
    it('deleteKeys_thenAliasExists_returnsFalse', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a stored template
      const id: string = trackId('900003');
      storeKeys(id, makeKey(1), makeKey(2));

      // When: delete it
      const existed: boolean = aliasExists(id);
      const deleted: boolean = deleteKeys(id);

      // Then: it existed then is gone
      expect(existed).assertTrue();
      expect(deleted).assertTrue();
      expect(aliasExists(id)).assertFalse();
    });

    /**
     * @tc.desc aliasExists for an absent template returns false test.
     * @tc.Co-authored-by Agent
     */
    it('aliasExists_absent_returnsFalse', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a template id that was never stored
      // When: check existence
      const existed: boolean = aliasExists('999998');

      // Then: false is returned
      expect(existed).assertFalse();
    });

    /**
     * @tc.desc updateAuthSecretAndSeq advances seq to 2 and keeps the shared key test.
     * @tc.Co-authored-by Agent
     */
    it('updateAuthSecretAndSeq_advancesSeq', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a stored template with seq=1
      const id: string = trackId('900004');
      storeKeys(id, makeKey(1), makeKey(2));

      // When: rotate the authenticator secret
      const newSeq: number | null = updateAuthSecretAndSeq(id, makeKey(9));
      const material: KeyMaterial | null = loadKeys(id);

      // Then: seq advanced to 2, secret replaced, shared key preserved
      expect(newSeq).assertEqual(2);
      expect(material).not().assertNull();
      const m: KeyMaterial = material as KeyMaterial;
      expect(m.authenticatorSecretSeq).assertEqual(2);
      expect(m.authenticatorSecret[0]).assertEqual(9);
      expect(m.sharedKey[0]).assertEqual(1);
    });

    /**
     * @tc.desc updateAuthSecretAndSeq for an absent template returns null test.
     * @tc.Co-authored-by Agent
     */
    it('updateAuthSecretAndSeq_absent_returnsNull', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a template id that was never stored
      // When: attempt to rotate
      const newSeq: number | null = updateAuthSecretAndSeq('999997', makeKey(1));

      // Then: null is returned
      expect(newSeq).assertNull();
    });

    /**
     * @tc.desc listAllTemplateIds includes a stored template id test.
     * @tc.Co-authored-by Agent
     */
    it('listAllTemplateIds_includesStoredTemplate', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a stored template
      const id: string = trackId('900005');
      storeKeys(id, makeKey(1), makeKey(2));

      // When: enumerate all templates
      const ids: string[] = listAllTemplateIds();

      // Then: the stored id is present
      expect(ids).assertContain(id);
    });

    /**
     * @tc.desc reconcile keeps valid templates and deletes the orphan test.
     * @tc.Co-authored-by Agent
     */
    it('reconcile_keepsValidAndDeletesOrphan', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: two stored templates, one of which will be treated as orphan
      const keepId: string = trackId('900006');
      const orphanId: string = trackId('900007');
      storeKeys(keepId, makeKey(1), makeKey(2));
      storeKeys(orphanId, makeKey(1), makeKey(2));

      // When: reconcile with every current template except the orphan
      const all: string[] = listAllTemplateIds();
      const valid: string[] = all.filter((x: string) => x !== orphanId);
      const held: string[] = reconcile(valid);

      // Then: the valid template is held, the orphan is deleted
      expect(held).assertContain(keepId);
      expect(held.indexOf(orphanId)).assertEqual(-1);
      expect(aliasExists(orphanId)).assertFalse();
    });
  });
}
