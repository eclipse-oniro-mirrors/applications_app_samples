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
import { CustomAuthenticatorService } from '../../../main/ets/service/CustomAuthenticatorService';
import { storeKeys, deleteKeys, aliasExists, listAllTemplateIds } from '../../../main/ets/store/KeyStore';
import { ResultCode } from '../../../main/ets/ipc/Types';
import type { InitAuthenticatorResult } from '../../../main/ets/ipc/Types';

// Minimal structural mirrors of the service's private session shapes, used only to inject
// controlled session state through reflection for cancel/cleanup verification.
interface TestAuthSession {
  sessionKey: Uint8Array;
  sharedKey: Uint8Array;
  authenticatorSecret: Uint8Array;
  cdaChallenge: number[];
  templateId: string;
  authenticatorSecretSeq: number;
  active: boolean;
}

interface TestEnrollSession {
  ecdhKeyPair: Object | null;
  challenge: number[];
  active: boolean;
}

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

export default function customAuthenticatorServiceTest() {
  describe('CustomAuthenticatorServiceTest', () => {
    // One service instance reused across cases; its constructor starts a background RSA keygen
    // that is irrelevant to the init/cancel/cleanup/remove paths exercised here.
    let service: CustomAuthenticatorService = new CustomAuthenticatorService();

    afterEach(() => {
      for (const id of createdIds) {
        deleteKeys(id);
      }
      createdIds = [];
    });

    /**
     * @tc.desc initAuthenticator returns SUCCESS with negotiated capabilities and held templates test.
     * @tc.Co-authored-by Agent
     */
    it('initAuthenticator_returnsCapabilitiesAndHeldTemplates',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: a stored template and the current valid template set
      const id: string = trackId('910001');
      storeKeys(id, makeKey(1), makeKey(2));
      const ids: string[] = listAllTemplateIds();

      // When: negotiate capabilities
      const result: InitAuthenticatorResult = service.initAuthenticator(ids);

      // Then: SUCCESS with the four single-algorithm capabilities and the held template
      expect(result.resultCode).assertEqual(ResultCode.SUCCESS);
      expect(result.initOutput.asymmetricKeyExchangeAlgorithms[0]).assertEqual(1);
      expect(result.initOutput.symmetricEncryptionAlgorithms[0]).assertEqual(1);
      expect(result.initOutput.authenticatorTemplateIds).assertContain(id);
      expect(result.initOutput.authenticatorTemplateIds.length).assertEqual(ids.length);
    });

    /**
     * @tc.desc cancel an unknown request id returns SUCCESS test.
     * @tc.Co-authored-by Agent
     */
    it('cancel_unknownRequestId_returnsSuccess',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, async (): Promise<void> => {
      // Given: no session exists for the request id
      // When: cancel it
      const resultCode: number = await service.cancel(88888);

      // Then: cancel is idempotent and returns SUCCESS
      expect(resultCode).assertEqual(ResultCode.SUCCESS);
    });

    /**
     * @tc.desc cancel an active auth session zeros its keys and removes the session test.
     * @tc.Co-authored-by Agent
     */
    it('cancel_withAuthSession_zerosKeysAndRemovesSession',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, async (): Promise<void> => {
      // Given: an injected active auth session
      const session: TestAuthSession = {
        sessionKey: makeKey(5),
        sharedKey: makeKey(6),
        authenticatorSecret: makeKey(7),
        cdaChallenge: [],
        templateId: 't-cancel',
        authenticatorSecretSeq: 1,
        active: true,
      };
      const sessions: Map<number, TestAuthSession> = new Map();
      sessions.set(1234, session);
      Reflect.set(service, 'authSessions', sessions);

      // When: cancel the session
      const resultCode: number = await service.cancel(1234);

      // Then: SUCCESS, the session is removed, and its key buffers are zeroed
      expect(resultCode).assertEqual(ResultCode.SUCCESS);
      const remaining: Map<number, TestAuthSession> =
        Reflect.get(service, 'authSessions') as Map<number, TestAuthSession>;
      expect(remaining.size).assertEqual(0);
      expect(session.sessionKey[0]).assertEqual(0);
      expect(session.sharedKey[0]).assertEqual(0);
      expect(session.authenticatorSecret[0]).assertEqual(0);
    });

    /**
     * @tc.desc cleanupAllSessions clears auth/enroll sessions and zeros auth keys test.
     * @tc.Co-authored-by Agent
     */
    it('cleanupAllSessions_clearsAllSessionsAndZerosKeys', TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, () => {
      // Given: one auth session and one enroll session injected
      const authSession: TestAuthSession = {
        sessionKey: makeKey(5),
        sharedKey: makeKey(6),
        authenticatorSecret: makeKey(7),
        cdaChallenge: [],
        templateId: 't-cleanup',
        authenticatorSecretSeq: 1,
        active: true,
      };
      const authSessions: Map<number, TestAuthSession> = new Map();
      authSessions.set(1, authSession);
      const enrollSession: TestEnrollSession = { ecdhKeyPair: null, challenge: [1, 2], active: true };
      const enrollSessions: Map<number, TestEnrollSession> = new Map();
      enrollSessions.set(2, enrollSession);
      Reflect.set(service, 'authSessions', authSessions);
      Reflect.set(service, 'enrollSessions', enrollSessions);

      // When: sweep all sessions
      service.cleanupAllSessions();

      // Then: both maps are cleared and the auth session keys are zeroed
      const afterAuth: Map<number, TestAuthSession> =
        Reflect.get(service, 'authSessions') as Map<number, TestAuthSession>;
      const afterEnroll: Map<number, TestEnrollSession> =
        Reflect.get(service, 'enrollSessions') as Map<number, TestEnrollSession>;
      expect(afterAuth.size).assertEqual(0);
      expect(afterEnroll.size).assertEqual(0);
      expect(authSession.sessionKey[0]).assertEqual(0);
      expect(authSession.authenticatorSecret[0]).assertEqual(0);
    });

    /**
     * @tc.desc remove an absent template returns NOT_ENROLLED test.
     * @tc.Co-authored-by Agent
     */
    it('remove_absentTemplate_returnsNotEnrolled',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, async (): Promise<void> => {
      // Given: a template id that was never stored
      // When: remove it
      const resultCode: number = await service.remove('999996');

      // Then: NOT_ENROLLED is returned
      expect(resultCode).assertEqual(ResultCode.NOT_ENROLLED);
    });

    /**
     * @tc.desc remove an existing template returns SUCCESS and deletes the record test.
     * @tc.Co-authored-by Agent
     */
    it('remove_existingTemplate_returnsSuccessAndDeletes',
      TestType.FUNCTION | Size.SMALLTEST | Level.LEVEL0, async (): Promise<void> => {
      // Given: a stored template
      const id: string = trackId('910002');
      storeKeys(id, makeKey(1), makeKey(2));
      const existedBefore: boolean = aliasExists(id);

      // When: remove it
      const resultCode: number = await service.remove(id);

      // Then: SUCCESS and the record is gone
      expect(existedBefore).assertTrue();
      expect(resultCode).assertEqual(ResultCode.SUCCESS);
      expect(aliasExists(id)).assertFalse();
    });
  });
}
