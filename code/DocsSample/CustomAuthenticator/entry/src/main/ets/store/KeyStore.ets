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

import { asset } from '@kit.AssetStoreKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = '[Sample_CustomAuthenticator]';
const DOMAIN = 0xF811;

const SHARED_KEY_LEN = 32;
const AUTH_SECRET_LEN = 32;
const SEQ_LEN = 4; // u32 little-endian (host order), 4 bytes
const SECRET_LEN = SHARED_KEY_LEN + AUTH_SECRET_LEN + SEQ_LEN; // 68
const ALIAS_PREFIX = 'custom_auth_';
const ENROLL_SEQ_INIT = 1; // seq=1 initial enroll value
const UINT32_MAX = 0xFFFFFFFF;

/**
 * Per-template key material.
 * authenticatorSecretSeq is a u32 with a safe decimal range (< 2^32); the HAP
 * side carries it as a number.
 */
export interface KeyMaterial {
  sharedKey: Uint8Array;
  authenticatorSecret: Uint8Array;
  authenticatorSecretSeq: number; // u32; 1 = initial enroll value, +1 per rotation
}

function stringToBytes(str: string): Uint8Array {
  const arr = new Uint8Array(str.length);
  for (let i = 0; i < str.length; i++) {
    arr[i] = str.charCodeAt(i);
  }
  return arr;
}

function bytesToString(bytes: Uint8Array): string {
  let str: string = '';
  for (let i = 0; i < bytes.length; i++) {
    str += String.fromCharCode(bytes[i]);
  }
  return str;
}

// ALIAS = custom_auth_{templateId}; templateId is encoded as a decimal string to avoid uint64 precision loss.
function buildAlias(templateId: string): Uint8Array {
  return stringToBytes(`${ALIAS_PREFIX}${templateId}`);
}

const GROUP_TAG = stringToBytes('ca_keys');

// u32 <-> 4 bytes little-endian (host order on ARM). Used only to (de)serialize the seq field of the 68B SECRET.
function encodeUint32Le(v: number): Uint8Array {
  if (v < 0 || v > UINT32_MAX) {
    throw new Error(`encodeUint32Le: value out of u32 range: ${v}`);
  }
  const bytes = new Uint8Array(SEQ_LEN);
  for (let i = 0; i < SEQ_LEN; i++) {
    bytes[i] = v & 0xFF;
    v = Math.floor(v / 256);
  }
  return bytes;
}

function decodeUint32Le(bytes: Uint8Array): number {
  if (bytes.length !== SEQ_LEN) {
    throw new Error(`decodeUint32Le: expected ${SEQ_LEN} bytes, got ${bytes.length}`);
  }
  let v: number = 0;
  for (let i = 0; i < SEQ_LEN; i++) {
    v |= (bytes[i] << (i * 8));
  }
  return v >>> 0; // ensure unsigned u32
}

/** Assemble the 68B SECRET = sharedKey(32) ‖ authenticatorSecret(32) ‖ seqLE(4). */
function buildSecret(sharedKey: Uint8Array, authenticatorSecret: Uint8Array, seq: number): Uint8Array {
  const seqLe = encodeUint32Le(seq);
  const secret = new Uint8Array(SECRET_LEN);
  secret.set(sharedKey, 0);
  secret.set(authenticatorSecret, SHARED_KEY_LEN);
  secret.set(seqLe, SHARED_KEY_LEN + AUTH_SECRET_LEN);
  return secret;
}

function parseSecret(secret: Uint8Array): KeyMaterial | null {
  if (secret.length !== SECRET_LEN) {
    hilog.error(DOMAIN, TAG, `parseSecret: bad length ${secret.length}, expect ${SECRET_LEN}`);
    return null;
  }
  return {
    sharedKey: secret.slice(0, SHARED_KEY_LEN),
    authenticatorSecret: secret.slice(SHARED_KEY_LEN, SHARED_KEY_LEN + AUTH_SECRET_LEN),
    authenticatorSecretSeq: decodeUint32Le(secret.slice(SHARED_KEY_LEN + AUTH_SECRET_LEN, SECRET_LEN)),
  };
}

/**
 * Store keys on enroll completion. The asset's unlock-availability attribute is
 * DEVICE_POWERED_ON so the record is available after the first unlock following
 * boot; SYNC_TYPE=NEVER excludes the record from full-device backup and
 * cross-device sync.
 *
 * Atomic overwrite semantics (storing to an existing ALIAS overwrites it —
 * semantically an update): first querySync for ATTRIBUTES only to decide whether
 * the ALIAS already exists — if it does, asset.updateSync atomically overwrites
 * the single SECRET; otherwise asset.addSync creates it. Both paths are atomic on
 * their own, and we never split into removeSync+addSync, eliminating the window
 * where a process crash between remove and add would permanently lose the key
 * record for that templateId — an unrecoverable key loss is more severe than
 * failing this store. On failure the old record is left untouched (updateSync
 * failure writes nothing; on addSync failure the record never existed), so the
 * caller retries on store failure.
 */
export function storeKeys(templateId: string, sharedKey: Uint8Array, authenticatorSecret: Uint8Array): boolean {
  const alias = buildAlias(templateId);
  const secret = buildSecret(sharedKey, authenticatorSecret, ENROLL_SEQ_INIT);
  const labelBytes = stringToBytes(templateId);
  let created: boolean = false;

  try {
    // Query ATTRIBUTES only (not the SECRET) to decide whether the ALIAS is already on disk —
    // if present go to update, otherwise add.
    // Note: under the asset API contract, querySync throws ASSET_NOT_FOUND ("The asset is not found.")
    // when no record matches, rather than returning an empty array. The existence probe must
    // therefore catch that exception and treat it as "not present"; otherwise the first enroll would
    // abort at the probe and never reach addSync.
    let exists: boolean = false;
    try {
      const existsQuery: Map<asset.Tag, asset.Value> = new Map();
      existsQuery.set(asset.Tag.ALIAS, alias);
      existsQuery.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ATTRIBUTES);
      exists = asset.querySync(existsQuery).length > 0;
    } catch (e) {
      exists = false; // ASSET_NOT_FOUND -> no record; fall through to addSync to create
    }

    if (exists) {
      // Already exists: atomically overwrite SECRET; the unlock-availability/SYNC_TYPE/LABEL
      // and other attributes are inherited unchanged from the old record.
      const updateQuery: Map<asset.Tag, asset.Value> = new Map();
      updateQuery.set(asset.Tag.ALIAS, alias);
      const attrsToUpdate: Map<asset.Tag, asset.Value> = new Map();
      attrsToUpdate.set(asset.Tag.SECRET, secret);
      asset.updateSync(updateQuery, attrsToUpdate);
    } else {
      // Does not exist: atomic create. ALIAS/SECRET/unlock-availability/SYNC_TYPE/LABEL
      // are written in one shot.
      const attrs: Map<asset.Tag, asset.Value> = new Map();
      attrs.set(asset.Tag.ALIAS, alias);
      attrs.set(asset.Tag.SECRET, secret);
      attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_POWERED_ON);
      attrs.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
      attrs.set(asset.Tag.DATA_LABEL_NORMAL_1, labelBytes);
      attrs.set(asset.Tag.DATA_LABEL_NORMAL_2, GROUP_TAG);
      asset.addSync(attrs);
      created = true;
    }
    hilog.info(DOMAIN, TAG, `storeKeys: templateId=${templateId} success (${created ? 'add' : 'update'})`);
    return true;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `storeKeys: templateId=${templateId} failed: ${e}`);
    return false;
  } finally {
    // best-effort zero: local 68B buffer used to assemble SECRET; unused after updateSync/addSync.
    secret.fill(0);
  }
}

/** Read keys at authenticate time. Returns null if the record is absent or corrupted (length != 68). */
export function loadKeys(templateId: string): KeyMaterial | null {
  const alias = buildAlias(templateId);
  const query: Map<asset.Tag, asset.Value> = new Map();
  query.set(asset.Tag.ALIAS, alias);
  query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);

  try {
    const results = asset.querySync(query);
    if (results.length === 0) {
      hilog.warn(DOMAIN, TAG, `loadKeys: templateId=${templateId} not found`);
      return null;
    }
    const secret = results[0].get(asset.Tag.SECRET) as Uint8Array;
    if (secret === undefined) {
      hilog.error(DOMAIN, TAG, `loadKeys: templateId=${templateId} no SECRET`);
      return null;
    }
    const material = parseSecret(secret);
    // best-effort zero: a copy of the full original SECRET bytes; parseSecret has already sliced
    // out each field to return to the caller, so the original full buffer is no longer used and
    // can be zeroed.
    secret.fill(0);
    return material;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `loadKeys: templateId=${templateId} failed: ${e}`);
    return null;
  }
}

/** Clean up keys on delete. */
export function deleteKeys(templateId: string): boolean {
  const alias = buildAlias(templateId);
  const query: Map<asset.Tag, asset.Value> = new Map();
  query.set(asset.Tag.ALIAS, alias);

  try {
    asset.removeSync(query);
    hilog.info(DOMAIN, TAG, `deleteKeys: templateId=${templateId} success`);
    return true;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `deleteKeys: templateId=${templateId} failed: ${e}`);
    return false;
  }
}

/**
 * Check existence by ALIAS (ATTRIBUTES only, SECRET not read); used by remove to
 * distinguish NOT_ENROLLED from a real delete failure.
 */
export function aliasExists(templateId: string): boolean {
  const query: Map<asset.Tag, asset.Value> = new Map();
  query.set(asset.Tag.ALIAS, buildAlias(templateId));
  query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ATTRIBUTES);
  try {
    return asset.querySync(query).length > 0;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `aliasExists: templateId=${templateId} query failed: ${e}`);
    return false;
  }
}

/**
 * Rotation: keep sharedKey, advance seq by 1 from the on-disk latest value, and atomically overwrite
 * authenticatorSecret' + seq' in a single record write.
 *
 * The seq increment is bound to the secret write in the same single update —
 * "a secret change is always accompanied by seq+1, and the old value is overwritten." Hence newSeq is
 * computed here from the freshly-loaded material (not a caller-supplied snapshot): computing it from
 * the beginAuthenticate snapshot would let a concurrent rotation on the same template between
 * beginAuthenticate and finishAuth make the snapshot-based seq fail to advance. We only use
 * asset.updateSync on the single record's SECRET, never degrading to remove+add: the latter is
 * non-atomic, and a crash between remove and add would lose the key record for that templateId
 * irrecoverably (losing a key is more severe than failing this operation — better to fail than to
 * delete-then-recreate).
 *
 * @returns the committed new seq on success; null if the record is absent, seq is already at the u32
 *          cap (cannot advance), or updateSync failed. On null the old record is left untouched (an
 *          updateSync failure does not rewrite what is already on disk), and this rotation is failed.
 */
export function updateAuthSecretAndSeq(templateId: string, newAuthenticatorSecret: Uint8Array): number | null {
  const material = loadKeys(templateId);
  if (!material) {
    hilog.error(DOMAIN, TAG, `updateAuthSecretAndSeq: templateId=${templateId} not found`);
    return null;
  }
  // Advance from the on-disk latest seq. material.authenticatorSecretSeq comes from decodeUint32Le's
  // >>> 0 (a safe u32), so +1 reaches 2^32 only at the cap — guard it here so encodeUint32Le (inside
  // buildSecret, which runs below OUTSIDE the try) never throws and breaks the null-on-failure contract.
  const newSeq = material.authenticatorSecretSeq + 1;
  if (newSeq > UINT32_MAX) {
    hilog.error(DOMAIN, TAG,
      `updateAuthSecretAndSeq: templateId=${templateId} seq cap reached (cannot advance past u32)`);
    material.sharedKey.fill(0);
    material.authenticatorSecret.fill(0);
    return null;
  }
  const alias = buildAlias(templateId);
  const newSecret = buildSecret(material.sharedKey, newAuthenticatorSecret, newSeq);
  // best-effort zero: material is the old-value copy returned by loadKeys; used only here to assemble
  // the new SECRET and then discarded.
  material.sharedKey.fill(0);
  material.authenticatorSecret.fill(0); // best-effort zero: old authenticatorSecret copy; unused after rotation.

  try {
    const query: Map<asset.Tag, asset.Value> = new Map();
    query.set(asset.Tag.ALIAS, alias);
    const attrsToUpdate: Map<asset.Tag, asset.Value> = new Map();
    attrsToUpdate.set(asset.Tag.SECRET, newSecret);
    asset.updateSync(query, attrsToUpdate);
    hilog.info(DOMAIN, TAG, `updateAuthSecretAndSeq: templateId=${templateId} seq=${newSeq} success`);
    return newSeq;
  } catch (e) {
    // Do not degrade to remove+add: the non-atomic path loses the key irrecoverably in the crash window.
    // Let the upper layer treat this as an auth failure / do not advance seq — the old record stays
    // as-is in SecurityAsset and can be retried next time.
    hilog.error(DOMAIN, TAG, `updateAuthSecretAndSeq: templateId=${templateId} updateSync failed: ${e}`);
    return null;
  } finally {
    // best-effort zero: local buffer used to assemble newSecret; unused whether the update succeeded or failed.
    newSecret.fill(0);
  }
}

/** Enumerate every templateId in this sandbox (= all templates of this user under this CA). */
export function listAllTemplateIds(): string[] {
  const query: Map<asset.Tag, asset.Value> = new Map();
  query.set(asset.Tag.DATA_LABEL_NORMAL_2, GROUP_TAG);
  query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ATTRIBUTES);

  try {
    const results = asset.querySync(query);
    const ids: string[] = [];
    for (const result of results) {
      const aliasBytes = result.get(asset.Tag.ALIAS) as Uint8Array;
      if (aliasBytes === undefined) {
        continue;
      }
      const aliasStr = bytesToString(aliasBytes);
      if (aliasStr.startsWith(ALIAS_PREFIX)) {
        const id = aliasStr.substring(ALIAS_PREFIX.length);
        if (id.length > 0) {
          ids.push(id);
        }
      }
    }
    ids.sort();
    hilog.info(DOMAIN, TAG, `listAllTemplateIds: found ${ids.length} templates`);
    return ids;
  } catch (e) {
    hilog.error(DOMAIN, TAG, `listAllTemplateIds: failed: ${e}`);
    return [];
  }
}

/**
 * Reconciliation: delete orphaned SecurityAsset records whose templateId is not in validTemplateIds.
 * Called by initAuthenticator (CT-driven; the CA cleans up orphaned records).
 *
 * @returns The list of templateIds still held and within the valid set after reconciliation
 *          (orphaned records have been deleted; orphaned records whose deletion failed are excluded;
 *          sorted in the order returned by listAllTemplateIds). Returns the list of templateIds
 *          currently held.
 */
export function reconcile(validTemplateIds: string[]): string[] {
  const all = listAllTemplateIds();
  const valid = new Set<string>(validTemplateIds);
  const held: string[] = [];
  let deletedCount: number = 0;
  for (const id of all) {
    if (valid.has(id)) {
      held.push(id);
    } else if (deleteKeys(id)) {
      deletedCount++;
    }
  }
  if (deletedCount > 0) {
    hilog.info(DOMAIN, TAG, `reconcile: deleted ${deletedCount} orphan templates, held=${held.length}`);
  }
  return held;
}
