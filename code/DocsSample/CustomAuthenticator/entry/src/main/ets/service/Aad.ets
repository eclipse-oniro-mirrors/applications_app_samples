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

const TAG = '[Sample_CustomAuthenticator]';
const DOMAIN = 0xF811;

/**
 * Context AAD constants for sessionKey AEAD payloads.
 *
 * Requirement: every AEAD call over a sessionKey transport payload must pass a fixed context AAD
 * whose value = "custom_auth." + message_type (ASCII bytes; it only contributes to the Tag, not to
 * the encryption). This binds the message context and rules out ciphertext misuse across message types.
 *
 * Storage encryption keys (spEncryptKey, authenticatorSecretEncryptKey) are single-purpose keys
 * with an empty AAD and are not used here.
 */

export const AAD_END_ENROLL_INPUT = 'custom_auth.end_enroll_input';   // CT->CA: decrypt EndEnrollInput
export const AAD_END_ENROLL_OUTPUT = 'custom_auth.end_enroll_output'; // CA->CT: encrypt EndEnrollOutput
export const AAD_ON_PROMPT = 'custom_auth.on_prompt';                 // CA->CT: encrypt onPrompt
export const AAD_ON_AUTH_RESULT = 'custom_auth.on_auth_result';       // CA->CT: encrypt onAuthResult

/**
 * Convert an ASCII string to a Uint8Array for use as an AEAD AAD.
 *
 * Fails fast on non-ASCII characters (codePoint > 127) by logging an error and returning an empty
 * array. Empty AAD causes AEAD Tag verification to fail, exposing the issue early rather than silently
 * truncating to corrupted bytes. All current AAD constants are pure ASCII.
 */
export function asciiToBytes(s: string): Uint8Array {
  for (let i = 0; i < s.length; i++) {
    const code = s.charCodeAt(i);
    if (code > 127) {
      hilog.error(DOMAIN, TAG, `Non-ASCII character at index ${i}: code=${code} in string="${s}"`);
      return new Uint8Array(0);  // Empty AAD → AEAD Tag mismatch → decrypt fail
    }
  }
  const arr = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) {
    arr[i] = s.charCodeAt(i);
  }
  return arr;
}
