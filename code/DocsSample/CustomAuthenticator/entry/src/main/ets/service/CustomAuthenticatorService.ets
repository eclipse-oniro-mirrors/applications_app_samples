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

import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  generateEcdhKeyPair,
  ecdhSharedSecret,
  hkdfDerive,
  aesGcmEncrypt,
  aesGcmDecrypt,
  generateRsaKeyPair,
  rsaOaepDecrypt,
  generateRandom,
  type EcdhKeyPair,
  type RsaKeyPair,
} from '../crypto/CryptoEngine';
import {
  storeKeys,
  loadKeys,
  deleteKeys,
  aliasExists,
  updateAuthSecretAndSeq,
  listAllTemplateIds,
  reconcile,
} from '../store/KeyStore';
import {
  encodePayload,
  decodePayload,
  encodePayloadField,
  decodePayloadField,
  decodeIntField,
  decodeStringField,
  requireField,
  rejectExtraFields,
} from '../codec/JsonPayload';
import {
  AAD_END_ENROLL_INPUT,
  AAD_END_ENROLL_OUTPUT,
  AAD_ON_PROMPT,
  AAD_ON_AUTH_RESULT,
  asciiToBytes,
} from './Aad';
import { ukey } from '../ukey/UKeyProvider';
import type {
  BeginEnrollInput,
  EnrollCallbackResult,
  EndEnrollInput,
  EndEnrollOutput,
  BeginAuthenticateInput,
  InitOutput,
  InitAuthenticatorResult,
  EncryptedData,
  AuthCallbackResult,
} from '../ipc/Types';
import { ResultCode, AsymmetricKeyExchangeAlgorithm, KeyDerivationAlgorithm, AsymmetricEncryptionAlgorithm,
  SymmetricEncryptionAlgorithm } from '../ipc/Types';

const TAG = '[Sample_CustomAuthenticator]';
const DOMAIN = 0xF811;
const SESSION_KEY_LEN = 32;
const AUTH_SECRET_LEN = 32;
const ENROLL_CHALLENGE_LEN = 8; // 64-bit random challenge
const FAIL_TEMPLATE_ID = '0'; // templateId=0 (none) on onAuthResult failure
// Debug switch (UI-driven via the Index.ets Toggle, AppStorage shared with the ExtAbility in the same process).
// true (default) = emit onPrompt and verify the UKey passcode (Model B — a wrong passcode fails auth);
// false = emit no onPrompt, beginAuthenticate completes inline (Model A — passcode verification skipped).
// EntryAbility pins the default each launch; beginAuthenticateSync falls back to true if AppStorage is unset
// (ExtAbility may run before the UI Ability has written AppStorage, e.g. SA-driven auth binds it directly).
export const CA_PROMPT_PASSCODE = 'ca_prompt_passcode';

interface EnrollSession {
  ecdhKeyPair: EcdhKeyPair | null;
  challenge: number[];
  active: boolean;
}

interface AuthSession {
  sessionKey: Uint8Array | null;
  rsaKeyPair: RsaKeyPair | null;
  cdaChallenge: number[];
  templateId: string; // chosen template for this auth
  sharedKey: Uint8Array;
  authenticatorSecret: Uint8Array;
  authenticatorSecretSeq: number; // currently persisted seq (u32, decimal-range safe)
  active: boolean;
}

interface BeginAuthResult {
  resultCode: number;
  templateId: string;
  encryptedData: EncryptedData;
  // true = beginAuthenticate completed inline (emitted onAuthResult directly, no onPrompt, Model A);
  // default/false = onPrompt emitted, or auth not started (waiting for submitPasscode /
  // handled per reply resultCode, Model B).
  completed?: boolean;
}

const EMPTY_ENCRYPTED_DATA: EncryptedData = { nonce: [], tag: [], ciphertext: [] };

function arraysEqual(a: Uint8Array, b: number[]): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (let i = 0; i < a.length; i++) {
    if (a[i] !== b[i]) {
      return false;
    }
  }
  return true;
}

function toEncryptedData(nonce: Uint8Array, tag: Uint8Array, ciphertext: Uint8Array): EncryptedData {
  return {
    nonce: Array.from(nonce),
    tag: Array.from(tag),
    ciphertext: Array.from(ciphertext),
  };
}

export class CustomAuthenticatorService {
  // Sessions keyed by requestId. Exclusive hardware-resource access control —
  // rejecting/queueing a new auth while one is in-flight to avoid driver state-machine confusion — is
  // a UKey hardware-backend responsibility. The reference UKeySimulator is stateless AppStorage and
  // needs none; a real UKeyProvider backend must enforce it (a service-layer busy-guard would also need
  // CS-side BUSY retry semantics, which the protocol does not currently define, so it is left to hardware).
  private enrollSessions: Map<number, EnrollSession> = new Map();
  private authSessions: Map<number, AuthSession> = new Map();
  private sharedRsaKeyPair: RsaKeyPair | null = null;
  // Single-flight guard for the fallback RSA-4096 keygen: if the constructor-time keygen failed, concurrent
  // Model B beginAuthenticateSync callers would each kick a separate RSA-4096 keygen. Caching the in-flight promise
  // makes them all await the same one; cleared on settle so a failed keygen retries on the next attempt.
  private rsaKeygenInFlight: Promise<RsaKeyPair | null> | null = null;
  // Constructor-time fire-and-forget RSA-4096 keygen (cold start). rsaReady serves as the ready
  // signal: the beginAuthenticateSync critical path awaits it, avoiding a duplicate keygen after reading null
  // and eliminating the cold-start race. Model A (no passcode) never awaits rsaReady, so a rejection here would
  // be unhandled — .catch() keeps the promise from rejecting (a failed keygen appears as sharedRsaKeyPair=null,
  // handled by the fallback in beginAuthenticateSync).
  private rsaReady: Promise<void>;

  constructor() {
    this.rsaReady = this.initRsaKey().catch((e: Object) => {
      hilog.error(DOMAIN, TAG, `initRsaKey rejected (unhandled in Model A): ${e}`);
    });
  }

  private async initRsaKey(): Promise<void> {
    this.sharedRsaKeyPair = await generateRsaKeyPair();
    if (this.sharedRsaKeyPair) {
      hilog.info(DOMAIN, TAG, 'initRsaKey: ready');
    }
  }

  /**
   * initAuthenticator: capability negotiation + CA-side state reconciliation.
   * Takes the set of valid templateIds on the SA (CT) side; CA deletes any orphaned SecurityAsset records
   * not in the set, and returns the CA's supported algorithm capabilities + the list of templateIds currently
   * held after reconciliation.
   */
  initAuthenticator(templateIds: string[]): InitAuthenticatorResult {
    // Reuse the reconciliation return value (templateIds still held and within the valid set),
    // avoiding redundant enumeration.
    const held = reconcile(templateIds);
    const initOutput: InitOutput = {
      asymmetricKeyExchangeAlgorithms: [AsymmetricKeyExchangeAlgorithm.ECDH_P256],
      asymmetricEncryptionAlgorithms: [AsymmetricEncryptionAlgorithm.RSA_4096_OAEP_SHA256],
      symmetricEncryptionAlgorithms: [SymmetricEncryptionAlgorithm.AES_256_GCM],
      keyDerivationAlgorithms: [KeyDerivationAlgorithm.HKDF_SHA256],
      authenticatorTemplateIds: held,
    };
    hilog.info(DOMAIN, TAG,
      `initAuthenticator: valid=${templateIds.length} held=${initOutput.authenticatorTemplateIds.length}`);
    const result: InitAuthenticatorResult = { resultCode: ResultCode.SUCCESS, initOutput: initOutput };
    return result;
  }

  // [Start enroll_process]
  async beginEnrollSync(input: BeginEnrollInput): Promise<EnrollCallbackResult> {
    if (this.enrollSessions.has(input.requestId)) {
      hilog.warn(DOMAIN, TAG, `beginEnrollSync: overwriting existing session for requestId=${input.requestId}`);
      this.enrollSessions.delete(input.requestId);
    }
    // algorithmParam is a reserved extension field; the current version carries no algorithm config.
    hilog.info(DOMAIN, TAG, `beginEnrollSync: requestId=${input.requestId} (algorithmParam reserved)`);

    const keyPair = await generateEcdhKeyPair();
    if (!keyPair) {
      hilog.error(DOMAIN, TAG, 'beginEnrollSync: ECDH keygen failed');
      return { resultCode: ResultCode.GENERAL_ERROR, challenge: [], publicKey: [] };
    }

    const challengeRaw = await generateRandom(ENROLL_CHALLENGE_LEN);
    if (!challengeRaw) {
      hilog.error(DOMAIN, TAG, 'beginEnrollSync: challenge generation failed');
      return { resultCode: ResultCode.GENERAL_ERROR, challenge: [], publicKey: [] };
    }
    const challenge = Array.from(challengeRaw);

    this.enrollSessions.set(input.requestId, { ecdhKeyPair: keyPair, challenge, active: true });

    hilog.info(DOMAIN, TAG,
      `beginEnrollSync: success, requestId=${input.requestId}, challengeLen=${challenge.length}, ` +
      `publicKeyLen=${keyPair.pubKey.length}`);
    return {
      resultCode: ResultCode.SUCCESS,
      challenge,
      publicKey: Array.from(keyPair.pubKey),
    };
  }

  async endEnroll(input: EndEnrollInput): Promise<EndEnrollOutput> {
    const session = this.enrollSessions.get(input.requestId);
    if (!session || !session.active || !session.ecdhKeyPair) {
      hilog.error(DOMAIN, TAG, `endEnroll: no active session for requestId=${input.requestId}`);
      return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
    }

    let sharedKey: Uint8Array | null = null;
    let sessionKey: Uint8Array | null = null;
    let authenticatorSecret: Uint8Array | null = null;
    try {
      const cdaPub = new Uint8Array(input.publicKey);
      sharedKey = await ecdhSharedSecret(session.ecdhKeyPair.keyPair, cdaPub);
      if (!sharedKey) {
        hilog.error(DOMAIN, TAG, 'endEnroll: ECDH agreement failed');
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }

      const salt = new Uint8Array(input.salt);
      sessionKey = await hkdfDerive(salt, new Uint8Array(0), sharedKey, SESSION_KEY_LEN);
      if (!sessionKey) {
        hilog.error(DOMAIN, TAG, 'endEnroll: HKDF derive failed');
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }

      // Decrypt EndEnrollInput; AAD is bound by message type.
      const decrypted = await aesGcmDecrypt(
        sessionKey,
        new Uint8Array(input.encryptedData.nonce),
        new Uint8Array(input.encryptedData.ciphertext),
        new Uint8Array(input.encryptedData.tag),
        asciiToBytes(AAD_END_ENROLL_INPUT),
      );
      if (!decrypted) {
        hilog.error(DOMAIN, TAG, 'endEnroll: AEAD decrypt failed');
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }

      // Strictly validate the inner JSON: required fields, reject extra fields, consistency checks.
      let payload: Record<string, Object | null>;
      try {
        payload = decodePayload(decrypted);
        rejectExtraFields(payload, ['user_id', 'template_id', 'authenticator_challenge']);
        requireField(payload, 'user_id');
        requireField(payload, 'template_id');
        requireField(payload, 'authenticator_challenge');
      } catch (e) {
        hilog.error(DOMAIN, TAG, `endEnroll: payload contract violation: ${e}`);
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }

      const payloadUserId = decodeIntField(payload['user_id']);
      if (payloadUserId === null || payloadUserId !== input.userId) {
        hilog.error(DOMAIN, TAG, 'endEnroll: user_id missing or mismatch');
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }

      // template_id: decimal string, consistent with the plaintext param; compared directly as strings.
      const payloadTemplateId = decodeStringField(payload['template_id']);
      if (payloadTemplateId === null || payloadTemplateId !== input.templateId) {
        hilog.error(DOMAIN, TAG, 'endEnroll: template_id missing or mismatch');
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }

      const authChallengeRaw = decodePayloadField(payload['authenticator_challenge']);
      if (authChallengeRaw === null || !arraysEqual(authChallengeRaw, session.challenge)) {
        hilog.error(DOMAIN, TAG, 'endEnroll: authenticator_challenge mismatch');
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }

      authenticatorSecret = await generateRandom(AUTH_SECRET_LEN);
      if (!authenticatorSecret) {
        hilog.error(DOMAIN, TAG, 'endEnroll: authenticatorSecret generation failed');
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }
      const cdaChallenge = new Uint8Array(input.challenge);

      const responsePayload = encodePayload({
        'user_id': input.userId,
        'cda_challenge': encodePayloadField(cdaChallenge),
        'authenticator_secret': encodePayloadField(authenticatorSecret),
      });

      const aeadResult = await aesGcmEncrypt(sessionKey, responsePayload, asciiToBytes(AAD_END_ENROLL_OUTPUT));
      if (!aeadResult) {
        hilog.error(DOMAIN, TAG, 'endEnroll: AEAD encrypt response failed');
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }

      // endEnroll does not repeat the per-user reconciliation: the primary reconciliation (deleting orphan
      // SecurityAsset records not in CT's valid templateId set) is already done by initAuthenticator at CA
      // connection-establish time, which precedes this enroll on the same connection.
      // userEnrolledTemplateIds is a redundant idempotent-fallback field the reference CA does not consume;
      // explicit deletes go through remove, and orphans left by a crashed enroll are cleaned at the next
      // connection-establish (initAuthenticator).
      const stored = storeKeys(input.templateId, sharedKey, authenticatorSecret);
      if (!stored) {
        hilog.error(DOMAIN, TAG, `endEnroll: storeKeys failed, templateId=${input.templateId}`);
        return { resultCode: ResultCode.GENERAL_ERROR, encryptedData: EMPTY_ENCRYPTED_DATA };
      }
      // Record the UKey binding to this template (opaque).
      ukey.onEnrolled(input.templateId);

      hilog.info(DOMAIN, TAG, `endEnroll: success, userId=${input.userId}, templateId=${input.templateId}`);
      return {
        resultCode: ResultCode.SUCCESS,
        encryptedData: toEncryptedData(aeadResult.nonce, aeadResult.tag, aeadResult.ciphertext),
      };
    } finally {
      // best-effort zero: sessionKey/sharedKey/authenticatorSecret are pure locals; AEAD is done and
      // storeKeys has already copied them (buildSecret uses new Uint8Array + .set()), so they are no longer
      // read and can be zeroed out. Clean on all paths (success and failure).
      if (sharedKey) {
        sharedKey.fill(0);
      }
      if (sessionKey) {
        sessionKey.fill(0);
      }
      if (authenticatorSecret) {
        authenticatorSecret.fill(0);
      }
      this.enrollSessions.delete(input.requestId);
    }
  }
  // [End enroll_process]

  // [Start authenticate_process]
  /**
   * beginAuthenticate: enumerates all templates in this sandbox (= all templates for that user) keyed by userId,
   * and per the "authenticate a specific template by present UKey" policy selects the template bound to the
   * present UKey to authenticate; fails if no present-UKey binding exists.
   * Each template has its own sharedKey/sessionKey; the onPrompt callback carries the templateId so CT can pick
   * the matching sharedKey.
   */
  async beginAuthenticateSync(input: BeginAuthenticateInput): Promise<BeginAuthResult> {
    if (this.authSessions.has(input.requestId)) {
      hilog.warn(DOMAIN, TAG, `beginAuthenticateSync: cleaning up existing session for requestId=${input.requestId}`);
      this.authSessions.delete(input.requestId);
    }

    const all = listAllTemplateIds();
    if (all.length === 0) {
      hilog.error(DOMAIN, TAG, `beginAuthenticateSync: no templates for userId=${input.userId}`);
      return { resultCode: ResultCode.NOT_ENROLLED, templateId: FAIL_TEMPLATE_ID, encryptedData: EMPTY_ENCRYPTED_DATA };
    }

    // Choose a template (the authenticator decides the auth policy autonomously): prefer "authenticate a specific
    // template by the current UKey" (UKey binding match); on no match (e.g. a new UKey: the present UKey identifier
    // differs from every template binding), fall back to "sequential attempt" — take the first entry. The
    // authenticatorSecret rotation and rebind are then triggered by submitPasscode's isNewUKey check.
    let chosen: string | null = ukey.getPresentTemplateId(all);
    if (chosen === null) {
      chosen = all[0];
      hilog.info(DOMAIN, TAG,
        `beginAuthenticateSync: no UKey binding match, sequential fallback to templateId=${chosen}`);
    }

    const material = loadKeys(chosen);
    if (!material) {
      hilog.error(DOMAIN, TAG, `beginAuthenticateSync: loadKeys failed for templateId=${chosen}`);
      return {
        resultCode: ResultCode.GENERAL_ERROR,
        templateId: FAIL_TEMPLATE_ID,
        encryptedData: EMPTY_ENCRYPTED_DATA,
      };
    }

    // algorithmParam is a reserved extension field; algorithm config is persisted with the template.
    hilog.info(DOMAIN, TAG,
      `beginAuthenticateSync: requestId=${input.requestId}, chosen=${chosen} (algorithmParam reserved)`);

    const salt = new Uint8Array(input.salt);
    const sessionKey = await hkdfDerive(salt, new Uint8Array(0), material.sharedKey, SESSION_KEY_LEN);
    if (!sessionKey) {
      material.sharedKey.fill(0);
      material.authenticatorSecret.fill(0);
      return {
        resultCode: ResultCode.GENERAL_ERROR,
        templateId: FAIL_TEMPLATE_ID,
        encryptedData: EMPTY_ENCRYPTED_DATA,
      };
    }

    // CA_PROMPT_PASSCODE selects the auth completion path: true (default) = emit onPrompt and verify the UKey
    // passcode via submitPasscode before completing (Model B — a wrong passcode fails auth); false = beginAuthenticate
    // completes inline, emitting no onPrompt and skipping passcode verification (Model A). The ?? true fallback covers
    // ExtAbility running before the UI Ability has written AppStorage (SA-driven auth binds the ExtAbility directly,
    // not via EntryAbility). The Index.ets Toggle flips it at runtime; EntryAbility resets the default each launch.
    // Warning: Model B requires the SA side to have called RegisterPasscodePromptCallback; otherwise PromptPasscode
    // fails (result=2) regardless of passcode correctness.
    const promptPasscode = AppStorage.get<boolean>(CA_PROMPT_PASSCODE) ?? true;
    if (!promptPasscode) {
      const directSession: AuthSession = {
        sessionKey,
        rsaKeyPair: null,
        cdaChallenge: input.challenge,
        templateId: chosen,
        sharedKey: material.sharedKey,
        authenticatorSecret: material.authenticatorSecret,
        authenticatorSecretSeq: material.authenticatorSecretSeq,
        active: true,
      };
      let authResult: AuthCallbackResult;
      try {
        authResult = await this.finishAuth(directSession);
      } finally {
        // best-effort zero: completes directly, the session is destroyed immediately.
        // Clear keys even if finishAuth throws.
        if (directSession.sessionKey) {
          directSession.sessionKey.fill(0);
        }
        if (directSession.sharedKey) {
          directSession.sharedKey.fill(0);
        }
        if (directSession.authenticatorSecret) {
          directSession.authenticatorSecret.fill(0);
        }
      }
      hilog.info(DOMAIN, TAG, `beginAuthenticateSync: direct complete (no onPrompt), templateId=${chosen}`);
      return {
        resultCode: authResult.resultCode,
        templateId: authResult.templateId,
        encryptedData: authResult.encryptedData,
        completed: true,
      };
    }

    // Await the constructor-time fire-and-forget initRsaKey (rsaReady) as the ready signal: it may still be in
    // cold-start RSA-4096 keygen. After awaiting the same promise, sharedRsaKeyPair is guaranteed ready
    // (if keygen succeeded), avoiding a duplicate keygen after the critical path reads null. In the rare case
    // constructor-time keygen failed, the else branch below regenerates on the spot as a fallback.
    await this.rsaReady;
    let rsaKeyPair: RsaKeyPair | null = this.sharedRsaKeyPair;
    if (rsaKeyPair) {
      hilog.info(DOMAIN, TAG, 'beginAuthenticateSync: using shared RSA key pair');
    } else {
      // Single-flight: the constructor-time keygen failed, so regenerate on the spot — but cache the in-flight
      // promise so concurrent Model B callers share one keygen instead of each starting their own. Cleared
      // on settle so a failed keygen (null) retries on the next attempt rather than caching the failure.
      if (!this.rsaKeygenInFlight) {
        this.rsaKeygenInFlight = generateRsaKeyPair();
      }
      rsaKeyPair = await this.rsaKeygenInFlight;
      this.rsaKeygenInFlight = null;
      if (rsaKeyPair) {
        this.sharedRsaKeyPair = rsaKeyPair;
      }
    }
    if (!rsaKeyPair) {
      hilog.error(DOMAIN, TAG, 'beginAuthenticateSync: RSA keygen failed');
      sessionKey.fill(0); // best-effort zero: local sessionKey not yet entered into a session
      material.sharedKey.fill(0);
      material.authenticatorSecret.fill(0);
      return {
        resultCode: ResultCode.GENERAL_ERROR,
        templateId: FAIL_TEMPLATE_ID,
        encryptedData: EMPTY_ENCRYPTED_DATA,
      };
    }

    const cdaChallenge = new Uint8Array(input.challenge);
    const payload = encodePayload({
      'cda_challenge': encodePayloadField(cdaChallenge),
      'public_key': encodePayloadField(rsaKeyPair.pubKey),
    });

    const aeadResult = await aesGcmEncrypt(
      sessionKey, payload, asciiToBytes(AAD_ON_PROMPT));
    if (!aeadResult) {
      sessionKey.fill(0); // best-effort zero: local sessionKey not yet entered into a session
      material.sharedKey.fill(0);
      material.authenticatorSecret.fill(0);
      return {
        resultCode: ResultCode.GENERAL_ERROR,
        templateId: FAIL_TEMPLATE_ID,
        encryptedData: EMPTY_ENCRYPTED_DATA,
      };
    }

    this.authSessions.set(input.requestId, {
      sessionKey,
      rsaKeyPair,
      cdaChallenge: input.challenge,
      templateId: chosen,
      sharedKey: material.sharedKey,
      authenticatorSecret: material.authenticatorSecret,
      authenticatorSecretSeq: material.authenticatorSecretSeq,
      active: true,
    });

    hilog.info(DOMAIN, TAG, `beginAuthenticateSync: success, userId=${input.userId}, templateId=${chosen}`);
    return {
      resultCode: ResultCode.SUCCESS,
      templateId: chosen,
      encryptedData: toEncryptedData(aeadResult.nonce, aeadResult.tag, aeadResult.ciphertext),
      completed: false,
    };
  }

  /**
   * submitPasscode: RSA-decrypts the passcode, verifies it via UKey, and returns the
   * authenticatorSecret (+ seq) on success.
   * Only called in "prompt mode" (CA_PROMPT_PASSCODE=true, beginAuthenticate has already emitted onPrompt).
   * When needPinAuth=false the passcode is empty; RSA decryption and verification are skipped
   * and it completes directly.
   */
  async submitPasscodeSync(requestId: number, passcodeCipherText: number[]): Promise<AuthCallbackResult> {
    const session = this.authSessions.get(requestId);
    if (!session || !session.active || !session.rsaKeyPair) {
      hilog.error(DOMAIN, TAG, `submitPasscodeSync: no active session for requestId=${requestId}`);
      return {
        resultCode: ResultCode.GENERAL_ERROR,
        templateId: FAIL_TEMPLATE_ID,
        encryptedData: EMPTY_ENCRYPTED_DATA,
      };
    }

    try {
      if (!session.sessionKey) {
        hilog.error(DOMAIN, TAG, 'submitPasscodeSync: sessionKey is null');
        return {
          resultCode: ResultCode.GENERAL_ERROR,
          templateId: FAIL_TEMPLATE_ID,
          encryptedData: EMPTY_ENCRYPTED_DATA,
        };
      }

      // When needPinAuth=false the passcode is empty; skip RSA decryption.
      if (passcodeCipherText.length === 0) {
        hilog.info(DOMAIN, TAG, 'submitPasscodeSync: no passcode (needPinAuth=false)');
      } else {
        const ciphertext = new Uint8Array(passcodeCipherText);
        const passcode = await rsaOaepDecrypt(session.rsaKeyPair.keyPair.priKey, ciphertext);
        if (!passcode) {
          hilog.error(DOMAIN, TAG, 'submitPasscodeSync: RSA decrypt failed');
          return {
            resultCode: ResultCode.GENERAL_ERROR,
            templateId: FAIL_TEMPLATE_ID,
            encryptedData: EMPTY_ENCRYPTED_DATA,
          };
        }
        // UKey verifies the passcode (bytes, no string conversion).
        const passcodeOk = ukey.verifyPasscode(passcode);
        passcode.fill(0); // best-effort zero: plaintext passcode, zero out after use.
        if (!passcodeOk) {
          hilog.warn(DOMAIN, TAG, 'submitPasscodeSync: passcode mismatch');
          return { resultCode: ResultCode.FAIL, templateId: FAIL_TEMPLATE_ID, encryptedData: EMPTY_ENCRYPTED_DATA };
        }
      }

      return await this.finishAuth(session);
    } finally {
      // best-effort zero: session is about to be destroyed; zero out internal key buffers.
      if (session.sessionKey) {
        session.sessionKey.fill(0);
      }
      if (session.sharedKey) {
        session.sharedKey.fill(0);
      }
      if (session.authenticatorSecret) {
        session.authenticatorSecret.fill(0);
      }
      this.authSessions.delete(requestId);
    }
  }

  /**
   * Complete auth: rotation check + build the onAuthResult AEAD payload.
   * In prompt mode it is called by submitPasscode (after passcode verification); in direct mode it is called
   * inline by beginAuthenticate. It does not touch the session lifecycle or session-key zeroing — that is the
   * caller's responsibility in finally / after completion.
   */
  private async finishAuth(session: AuthSession): Promise<AuthCallbackResult> {
    const sessionKey = session.sessionKey;
    if (!sessionKey) {
      hilog.error(DOMAIN, TAG, 'finishAuth: sessionKey is null');
      return {
        resultCode: ResultCode.GENERAL_ERROR,
        templateId: FAIL_TEMPLATE_ID,
        encryptedData: EMPTY_ENCRYPTED_DATA,
      };
    }

    // Rotation check (CA opt-in trigger): updateAuthSecretAndSeq advances seq from the on-disk latest value and
    // binds the seq increment to the secret write in the same update — so a concurrent rotation on the same
    // template between beginAuthenticate and finishAuth cannot make seq fail to advance.
    const rotate = ukey.shouldRotate(session.templateId);
    let finalSecret: Uint8Array = session.authenticatorSecret;
    let finalSeq: number = session.authenticatorSecretSeq;
    let newSecret: Uint8Array | null = null; // new secret generated on the rotation path (zeroed after use)
    if (rotate) {
      newSecret = await generateRandom(AUTH_SECRET_LEN);
      if (!newSecret) {
        hilog.error(DOMAIN, TAG, `finishAuth: rotation secret generation failed, templateId=${session.templateId}`);
        return {
          resultCode: ResultCode.GENERAL_ERROR,
          templateId: FAIL_TEMPLATE_ID,
          encryptedData: EMPTY_ENCRYPTED_DATA,
        };
      }
      // (Re)load latest seq, advance +1, write secret‖seq atomically; returns the committed newSeq, or null on
      // failure (record absent / seq cap / updateSync error). On null the on-disk record is untouched and the
      // in-memory seq must not advance — return GENERAL_ERROR so the upper layer replies onAuthResult(failure).
      const committedSeq = updateAuthSecretAndSeq(session.templateId, newSecret);
      if (committedSeq === null) {
        hilog.error(DOMAIN, TAG, `finishAuth: rotation store failed, templateId=${session.templateId}`);
        newSecret.fill(0); // best-effort zero
        return {
          resultCode: ResultCode.GENERAL_ERROR,
          templateId: FAIL_TEMPLATE_ID,
          encryptedData: EMPTY_ENCRYPTED_DATA,
        };
      }
      ukey.onRotated(session.templateId);
      finalSecret = newSecret;
      finalSeq = committedSeq;
      hilog.info(DOMAIN, TAG, `finishAuth: rotated, templateId=${session.templateId}, seq=${committedSeq}`);
    }

    const cdaChallenge = new Uint8Array(session.cdaChallenge);
    // auth_secret_seq is a u32 JSON number (bare number, not a string): distinct from template_id (u64, encoded as
    // a decimal string because ArkTS/JSON numbers are double-precision and cannot losslessly carry u64). A u32 fits
    // exactly in a JSON number, so it is emitted as a raw number, e.g. {"auth_secret_seq": 3}.
    const resultPayload = encodePayload({
      'cda_challenge': encodePayloadField(cdaChallenge),
      'authenticator_secret': encodePayloadField(finalSecret),
      'auth_secret_seq': finalSeq, // u32 → bare JSON number
    });
    if (newSecret) {
      // best-effort zero: the rotated new secret has been written to the SecurityAsset
      // (updateAuthSecretAndSeq copies it internally); zero out the local copy.
      newSecret.fill(0);
    }

    const aeadResult = await aesGcmEncrypt(
      sessionKey, resultPayload, asciiToBytes(AAD_ON_AUTH_RESULT));
    if (!aeadResult) {
      return {
        resultCode: ResultCode.GENERAL_ERROR,
        templateId: FAIL_TEMPLATE_ID,
        encryptedData: EMPTY_ENCRYPTED_DATA,
      };
    }

    hilog.info(DOMAIN, TAG,
      `finishAuth: success, templateId=${session.templateId}, rotated=${rotate}, seq=${finalSeq}`);
    return {
      resultCode: ResultCode.SUCCESS,
      templateId: session.templateId,
      encryptedData: toEncryptedData(aeadResult.nonce, aeadResult.tag, aeadResult.ciphertext),
    };
  }
  // [End authenticate_process]

  // [Start remove_process]
  async remove(templateId: string): Promise<number> {
    // Check existence by ALIAS first to distinguish NOT_ENROLLED (absent) from
    // GENERAL_ERROR (present but delete failed).
    // For a corrupted record the ALIAS still exists → goes through the delete path
    // (removeSync matches by ALIAS, independent of SECRET contents).
    if (!aliasExists(templateId)) {
      hilog.info(DOMAIN, TAG, `remove: templateId=${templateId} not enrolled`);
      return ResultCode.NOT_ENROLLED;
    }
    const ok = deleteKeys(templateId);
    hilog.info(DOMAIN, TAG, `remove: templateId=${templateId}, result=${ok}`);
    return ok ? ResultCode.SUCCESS : ResultCode.GENERAL_ERROR;
  }
  // [End remove_process]

  async cancel(requestId: number): Promise<number> {
    // best-effort zero: canceling the session terminates key usage; zero out internal Uint8Array buffers first, then
    // delete — consistent with submitPasscode's finally zeroing policy. ECDH/RSA private keys are opaque crypto
    // objects and cannot be fill(0)'d from ArkTS.
    const authSession = this.authSessions.get(requestId);
    if (authSession) {
      if (authSession.sessionKey) {
        authSession.sessionKey.fill(0);
      }
      if (authSession.sharedKey) {
        authSession.sharedKey.fill(0);
      }
      if (authSession.authenticatorSecret) {
        authSession.authenticatorSecret.fill(0);
      }
    }
    this.enrollSessions.delete(requestId);
    this.authSessions.delete(requestId);
    hilog.info(DOMAIN, TAG, `cancel: requestId=${requestId}`);
    return ResultCode.SUCCESS;
  }

  /**
   * Lifecycle sweep: zero and drop every in-flight session. A Model B pending auth/enroll session leaks its
   * sessionKey/sharedKey/authenticatorSecret if the peer disconnects or the extension is destroyed without
   * submitPasscode/cancel. Called by the stub (dispose) from the ExtensionAbility onDisconnect/onDestroy.
   */
  cleanupAllSessions(): void {
    let authCount: number = 0;
    for (const session of this.authSessions.values()) {
      if (session.sessionKey) {
        session.sessionKey.fill(0);
      }
      if (session.sharedKey) {
        session.sharedKey.fill(0);
      }
      if (session.authenticatorSecret) {
        session.authenticatorSecret.fill(0);
      }
      authCount++;
    }
    const enrollCount = this.enrollSessions.size; // EnrollSession holds no Uint8Array key buffers to zero
    this.authSessions.clear();
    this.enrollSessions.clear();
    if (authCount > 0 || enrollCount > 0) {
      hilog.info(DOMAIN, TAG, `cleanupAllSessions: cleared auth=${authCount} enroll=${enrollCount}`);
    }
  }
}
