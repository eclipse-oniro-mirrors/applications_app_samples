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
import { ukeySimulator } from './UKeySimulator';

/**
 * UKeyProvider - the "external UKey hardware" authentication-orchestration
 * contract seam.
 *
 * All UKey interactions are treated as opaque calls made by the CA to external
 * hardware; SecurityAsset stores no UKey identifier:
 *  - Enroll: the CA runs its "internal enrollment logic (e.g. UKey enrollment, etc.)"
 *    and records the UKey-to-template binding.
 *  - Authenticate: after loading all the user's templates, the CA "decides
 *    autonomously on the authentication policy (authenticate a specific template
 *    against the current UKey / ...)".
 *  - Passcode: the access password of the UKey device, "collected and verified
 *    by CustomAuthenticator".
 *  - Rotation: "opt CA triggers authenticatorSecret rotation" - CA rotation policy.
 *
 * Therefore the CA's auth logic interacts with the UKey only through this seam,
 * and does not directly hold any UKey identifier / PIN / replacement detection.
 * The reference implementation composes these semantics from UKeySimulator
 * primitives; the UKey hardware's own state (present id / PIN / bindings /
 * pending-rotation) is managed by UKeySimulator and is NOT exposed on this
 * contract. In a real deployment, implement the UKeyProvider interface with a
 * hardware backend and replace the `ukey` singleton.
 */

const TAG = '[Sample_CustomAuthenticator]';
const DOMAIN = 0xF811;

/** UKey hardware contract seam. */
export interface UKeyProvider {
  /** Enroll complete: UKey records the binding to this templateId (opaque). */
  onEnrolled(templateId: string): void;
  /**
   * Which template in candidates the present UKey is bound to (authenticate a specific
   * template against the current UKey); returns null if no match.
   */
  getPresentTemplateId(candidates: string[]): string | null;
  /** UKey verifies Passcode/PIN (passcode as bytes). */
  verifyPasscode(passcode: Uint8Array): boolean;
  /**
   * CA rotation policy: whether the currently present UKey is a new UKey for
   * this templateId ("compare the current UKey hardware id against the id bound
   * at enroll time; a mismatch means replacement" -> opt CA triggers
   * authenticatorSecret rotation).
   * That is, `binding(templateId) !== presentUKeyId`; returns false when there
   * is no binding (not a UKey enrollment).
   */
  shouldRotate(templateId: string): boolean;
  /**
   * After successful rotation: rebind the UKey to the currently present UKey so the
   * new UKey for this templateId takes effect (the old binding is invalidated; opaque).
   */
  onRotated(templateId: string): void;
}

/**
 * Reference implementation: composes the orchestration contract from UKeySimulator
 * primitives. Not real hardware - in a production deployment, replace this with a
 * real hardware backend (implement the UKeyProvider interface). Replacement
 * detection is expressed as "present UKey id != bound id" rather than a
 * standalone boolean flag.
 */
export class ReferenceUKeyProvider implements UKeyProvider {
  private sim = ukeySimulator;

  onEnrolled(templateId: string): void {
    const id = this.sim.currentUKeyId();
    this.sim.setBinding(templateId, id);
    hilog.info(DOMAIN, TAG, `onEnrolled: templateId=${templateId} bound to ukey=${id}`);
  }

  getPresentTemplateId(candidates: string[]): string | null {
    const present = this.sim.currentUKeyId();
    for (const t of candidates) {
      if (this.sim.getBoundUKeyId(t) === present) {
        return t;
      }
    }
    return null;
  }

  verifyPasscode(passcode: Uint8Array): boolean {
    const pin = this.sim.getUKeyPin();
    if (passcode.length !== pin.length) {
      return false;
    }
    for (let i = 0; i < pin.length; i++) {
      if (passcode[i] !== pin.charCodeAt(i)) {
        return false;
      }
    }
    return true;
  }

  shouldRotate(templateId: string): boolean {
    // Replacement detection: present UKey hardware id != the id bound to this
    // templateId at enroll time. With no binding (template not enrolled via UKey,
    // or binding lost) there is no old UKey to compare against, so return false.
    const bound = this.sim.getBoundUKeyId(templateId);
    if (bound === null) {
      return false;
    }
    return bound !== this.sim.currentUKeyId();
  }

  onRotated(templateId: string): void {
    // After rotation, rebind this templateId to the currently present UKey (the
    // old UKey binding is invalidated; the new UKey takes effect).
    // After rebinding, shouldRotate naturally returns false again (binding ==
    // present UKey); no separate replacement signal is needed.
    const id = this.sim.currentUKeyId();
    this.sim.setBinding(templateId, id);
    this.sim.clearPending(templateId);
    hilog.info(DOMAIN, TAG, `onRotated: templateId=${templateId} rebound to ukey=${id}`);
  }
}

/** Singleton. In a real deployment, replace this with a hardware backend (implement UKeyProvider). */
export const ukey: ReferenceUKeyProvider = new ReferenceUKeyProvider();
