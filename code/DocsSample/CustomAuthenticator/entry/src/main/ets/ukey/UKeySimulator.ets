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

/**
 * UKeySimulator — full set of read/write primitives for the UKey hardware simulated state
 * (reference backend, not real hardware).
 *
 * The design treats the UKey as an opaque call CA makes to external hardware (see the
 * UKeyProvider contract seam). This module uses AppStorage to simulate "the UKey hardware's
 * own storage" (present id / PIN / per-template binding / pending rotation), consumed by two
 * parties:
 *  - ReferenceUKeyProvider: composes the authentication orchestration contract from this
 *    module's primitives (onEnrolled/onRotated/shouldRotate ...).
 *  - Debug UI (pages/Index) / initialization (EntryAbility): directly read/write the present
 *    UKey, simulate rotation, etc.
 *
 * In a real deployment a hardware backend implements the UKeyProvider contract; this
 * simulated state is not involved.
 */

const UKEY_BINDING_PREFIX = 'ukey_binding_'; // template -> UKeyId binding (recorded by UKey at enroll time)
// debug: original binding stashed by markRotate, used by clearRotate to undo
const UKEY_PENDING_PREFIX = 'ukey_pending_';
const PENDING_NEW_UKEY_SUFFIX = ':new';
const DEFAULT_PRESENT_ID = 'ukey-default';
export const DEFAULT_PIN = '111111';

/** AppStorage keys — simulated UKey hardware state (not CA's SecurityAsset); settable via debug UI / tests. */
export const UKEY_PRESENT_ID = 'ukey_present_id'; // present UKey hardware id
export const UKEY_PIN = 'ukey_pin'; // PIN of the present UKey

/**
 * UKey hardware simulated-state manager: present id, PIN, per-template binding, pending rotation.
 * Rotation is expressed as "present UKey id != bound id" rather than a standalone boolean flag.
 */
export class UKeySimulator {
  /** Initialize default UKey state (called by EntryAbility). */
  initDefaults(): void {
    if (!AppStorage.has(UKEY_PRESENT_ID)) {
      AppStorage.setOrCreate(UKEY_PRESENT_ID, DEFAULT_PRESENT_ID);
    }
    if (!AppStorage.has(UKEY_PIN)) {
      AppStorage.setOrCreate(UKEY_PIN, DEFAULT_PIN);
    }
  }

  /** Current present UKey hardware id. */
  currentUKeyId(): string {
    return AppStorage.get<string>(UKEY_PRESENT_ID) ?? DEFAULT_PRESENT_ID;
  }

  /** UKey hardware id bound to this templateId (recorded at enroll time); null if unbound. */
  getBoundUKeyId(templateId: string): string | null {
    const bound = AppStorage.get<string>(`${UKEY_BINDING_PREFIX}${templateId}`);
    return bound ? bound : null;
  }

  /** Write the UKey binding for this templateId (reused by contract onEnrolled/onRotated). */
  setBinding(templateId: string, uKeyId: string): void {
    AppStorage.setOrCreate(`${UKEY_BINDING_PREFIX}${templateId}`, uKeyId);
  }

  /** PIN of the present UKey. */
  getUKeyPin(): string {
    return AppStorage.get<string>(UKEY_PIN) ?? DEFAULT_PIN;
  }

  /** Clear the pending-rotation original value for this templateId (reused by contract onRotated). */
  clearPending(templateId: string): void {
    AppStorage.set(`${UKEY_PENDING_PREFIX}${templateId}`, '');
  }

  // --- Driven by debug UI (pages/Index) / tests ---
  // Simulate a "UKey rotation": rewrite this templateId's binding to a new-UKey sentinel (!= present UKey)
  // so the next auth's ReferenceUKeyProvider.shouldRotate(templateId) returns true.

  /**
   * Simulate rotation: rewrite this templateId's bound UKey to a new-UKey sentinel (!= present UKey),
   * so shouldRotate(templateId) returns true on the next auth. No-op if no binding exists yet (not enrolled).
   */
  markRotate(templateId: string): void {
    const bound = this.getBoundUKeyId(templateId);
    if (bound === null) {
      return; // an unenrolled template has no binding to compare against; do not simulate rotation.
    }
    const newId = `${bound}${PENDING_NEW_UKEY_SUFFIX}`;
    this.setBinding(templateId, newId);
    AppStorage.setOrCreate(`${UKEY_PENDING_PREFIX}${templateId}`, bound); // record original for clearRotate to undo
  }

  /** Undo rotation simulation: restore this template's original bound UKey (if markRotate rewrote it), else no-op. */
  clearRotate(templateId: string): void {
    const pending = AppStorage.get<string>(`${UKEY_PENDING_PREFIX}${templateId}`);
    if (pending !== undefined && pending !== null && pending !== '') {
      this.setBinding(templateId, pending);
      this.clearPending(templateId);
    }
  }
}

/**
 * Singleton (mirrors the reference backend simulated state). In a real deployment a
 * hardware backend implements the UKeyProvider contract; this simulated state is not used.
 */
export const ukeySimulator: UKeySimulator = new UKeySimulator();
