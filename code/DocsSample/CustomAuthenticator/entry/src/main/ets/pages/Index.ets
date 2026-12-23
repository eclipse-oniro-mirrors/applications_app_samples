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
import { ukey } from '../ukey/UKeyProvider';
import { ukeySimulator, UKEY_PIN, DEFAULT_PIN } from '../ukey/UKeySimulator';
import { listAllTemplateIds, deleteKeys, loadKeys } from '../store/KeyStore';
import type { KeyMaterial } from '../store/KeyStore';
import { CA_PROMPT_PASSCODE } from '../service/CustomAuthenticatorService';

const TAG = '[Sample_CustomAuthenticator]';
const DOMAIN = 0xF811;
const KEY_LEN = 32; // expected sharedKey / authenticatorSecret length
const POLL_INTERVAL_MS = 2000; // auto-refresh interval for enrolled bindings
const TEMPLATE_ID_HEX_LEN = 16; // uint64 hex digits
const TIMER_NONE = -1;

// Display info for a single template (parsed from the SecurityAsset by loadKeys).
// Only the length and a hex preview are retained; the raw key bytes are never stored.
interface TemplateInfo {
  templateId: string;       // uint64 decimal string (storage index)
  templateIdHex: string;    // 0x + 16-digit hex, for cross-checking with HDI/SA logs (e.g. 0x00020000)
  seq: string;              // authenticatorSecretSeq (0 = invalid, enroll = 1, +1 per rotation)
  sharedKeyLen: number;     // expected 32
  authSecretLen: number;    // expected 32
  intact: boolean;          // lengths are correct and loadKeys succeeded
  boundUKey: string;        // hardware id of the UKey bound to this template (via UKeyProvider; '(none)' if unbound)
  rotatePending: boolean;   // present UKey != bound UKey -> rotation triggered on next auth (ukey.shouldRotate)
}

function templateIdHex(id: string): string {
  try {
    return '0x' + BigInt(id).toString(16).padStart(TEMPLATE_ID_HEX_LEN, '0');
  } catch (_) {
    return '(invalid)';
  }
}

@Entry
@Component
struct Index {
  @StorageProp(UKEY_PIN) ukeyPin: string = DEFAULT_PIN;
  @StorageProp(CA_PROMPT_PASSCODE) promptPasscode: boolean = false;
  @State logText: string = '';
  @State templates: TemplateInfo[] = [];
  @State presentUKey: string = '';
  private pollTimer: number = TIMER_NONE; // Enrolled Bindings auto-refresh interval handle

  aboutToAppear(): void {
    this.log('Config initialized');
    this.refreshBindings();
    // Enroll/delete happen out-of-band (the SA drives them over IPC into the ExtAbility, or this UI's own buttons
    // trigger them), with no direct callback into this page. Poll the SecurityAsset every 2s so newly enrolled /
    // deleted bindings appear without manually hitting Refresh. silent=true keeps the Event Log
    // from filling each tick.
    this.pollTimer = setInterval(() => {
      this.refreshBindings(true);
    }, POLL_INTERVAL_MS);
  }

  aboutToDisappear(): void {
    if (this.pollTimer !== TIMER_NONE) {
      clearInterval(this.pollTimer);
      this.pollTimer = TIMER_NONE;
    }
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        // Title
        Text($r('app.string.app_name'))
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .margin({ top: 40 })

        // Status
        Row({ space: 8 }) {
          Text($r('app.string.service_ready'))
            .fontSize(14)
            .fontColor('#4CAF50')
          Text($r('app.string.status_summary', this.templates.length, this.presentUKey))
            .fontSize(13)
            .fontColor('#666666')
        }

        Divider()
          .margin({ top: 4, bottom: 4 })

        // UKey PIN Section
        this.PinSection()

        Divider()
          .margin({ top: 4, bottom: 4 })

        // Auth Mode Section (onPrompt toggle)
        this.AuthModeSection()

        Divider()
          .margin({ top: 4, bottom: 4 })

        // Enrolled Bindings Section
        this.BindingsSection()

        Divider()
          .margin({ top: 4, bottom: 4 })

        // Event Log Section
        this.LogSection()
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 20, right: 20, bottom: 30 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Auto)
  }

  @Builder
  PinSection() {
    Column({ space: 8 }) {
      Text($r('app.string.ukey_pin'))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .alignSelf(ItemAlign.Start)

      Row({ space: 24 }) {
        Row({ space: 6 }) {
          Radio({ value: 'pin1', group: 'ukeyPin' })
            .checked(this.ukeyPin === '111111')
            .onChange((isChecked: boolean) => {
              if (isChecked) {
                AppStorage.setOrCreate(UKEY_PIN, '111111');
                this.log('PIN set to 111111');
              }
            })
          Text('111111')
            .fontSize(14)
        }

        Row({ space: 6 }) {
          Radio({ value: 'pin2', group: 'ukeyPin' })
            .checked(this.ukeyPin === '222222')
            .onChange((isChecked: boolean) => {
              if (isChecked) {
                AppStorage.setOrCreate(UKEY_PIN, '222222');
                this.log('PIN set to 222222');
              }
            })
          Text('222222')
            .fontSize(14)
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  AuthModeSection() {
    Column({ space: 8 }) {
      Row() {
        Column({ space: 1 }) {
          Text($r('app.string.passcode_prompt'))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
          Text(this.promptPasscode
            ? $r('app.string.passcode_on_desc')
            : $r('app.string.passcode_off_desc'))
            .fontSize(11)
            .fontColor('#888888')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.promptPasscode })
          .onChange((on: boolean) => {
            AppStorage.setOrCreate(CA_PROMPT_PASSCODE, on);
            this.log(`Passcode prompt (send onPrompt) = ${on ? 'ON (Model B)' : 'OFF (Model A)'}`);
          })
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  BindingsSection() {
    Column({ space: 8 }) {
      Row() {
        Text($r('app.string.enrolled_bindings'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)

        Button($r('app.string.refresh'))
          .fontSize(12)
          .height(28)
          .padding({ left: 8, right: 8 })
          .onClick(() => {
            this.refreshBindings();
          })
      }
      .width('100%')

      if (this.templates.length === 0) {
        Text($r('app.string.no_templates'))
          .fontSize(13)
          .fontColor('#999999')
          .width('100%')
      } else {
        ForEach(this.templates, (t: TemplateInfo) => {
          this.BindingCard(t)
        }, (t: TemplateInfo) => t.templateId)
      }

      // Operation hints
      Column({ space: 2 }) {
        Text($r('app.string.rotation_hint'))
          .fontSize(11)
          .fontColor('#888888')
        Text($r('app.string.delete_hint'))
          .fontSize(11)
          .fontColor('#888888')
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  BindingCard(t: TemplateInfo) {
    Column({ space: 4 }) {
      // Row 1: templateId (decimal + hex) + action buttons
      Row() {
        Column({ space: 1 }) {
          Text($r('app.string.template_title', t.templateId))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
          Text(t.templateIdHex)
            .fontSize(11)
            .fontColor('#888888')
            .fontFamily('monospace')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        // Rotation toggle: unmarked -> "⟳ rotate" (markRotate); marked -> "↩ cancel" (clearRotate)
        Button(t.rotatePending ? $r('app.string.cancel_rotation') : $r('app.string.rotate'))
          .fontSize(12)
          .height(28)
          .padding({ left: 8, right: 8 })
          .fontColor(t.rotatePending ? '#FF9800' : '#333333')
          .backgroundColor(t.rotatePending ? '#FFF3E0' : '#F0F0F0')
          .onClick(() => {
            if (t.rotatePending) {
              ukeySimulator.clearRotate(t.templateId);
              this.log(`Cancelled rotation for template=${t.templateId}`);
            } else {
              ukeySimulator.markRotate(t.templateId);
              this.log(`Marked template=${t.templateId} for rotation (new UKey next auth)`);
            }
            this.refreshBindings();
          })

        Button($r('app.string.delete'))
          .fontSize(12)
          .height(28)
          .padding({ left: 8, right: 8 })
          .fontColor('#F44336')
          .backgroundColor('#FFEBEE')
          .margin({ left: 8 })
          .onClick(() => {
            const ok: boolean = deleteKeys(t.templateId);
            if (ok) {
              this.log(`Deleted template=${t.templateId}`);
            } else {
              this.log(`Delete failed for template=${t.templateId}`);
            }
            ukeySimulator.clearRotate(t.templateId);
            this.refreshBindings();
          })
      }
      .width('100%')

      // Row 2: key + binding details, for troubleshooting
      if (t.intact) {
        Column({ space: 2 }) {
          Row({ space: 8 }) {
            Text($r('app.string.binding_seq', t.seq))
              .fontSize(11)
              .fontColor('#555555')
            Text($r('app.string.binding_shared_key_len', t.sharedKeyLen))
              .fontSize(11)
              .fontColor('#555555')
            if (t.rotatePending) {
              Text($r('app.string.pending_rotation'))
                .fontSize(11)
                .fontColor('#FF9800')
            } else {
              Text($r('app.string.matches_present'))
                .fontSize(11)
                .fontColor('#4CAF50')
            }
          }
          Text($r('app.string.bound_ukey', t.boundUKey))
            .fontSize(10)
            .fontColor('#777777')
            .fontFamily('monospace')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding({ left: 4, top: 2 })
      } else {
        Text($r('app.string.record_unreadable'))
          .fontSize(11)
          .fontColor('#F44336')
          .padding({ left: 4, top: 2 })
      }
    }
    .width('100%')
    .padding({ top: 6, bottom: 6, left: 6, right: 6 })
    .margin({ top: 4 })
    .borderRadius(8)
    .backgroundColor('#FAFAFA')
  }

  @Builder
  LogSection() {
    Column({ space: 4 }) {
      Row() {
        Text($r('app.string.event_log'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)

        Button($r('app.string.clear'))
          .fontSize(12)
          .height(28)
          .padding({ left: 8, right: 8 })
          .onClick(() => {
            this.logText = '';
          })
      }
      .width('100%')

      Scroll() {
        Text(this.logText)
          .fontSize(11)
          .fontColor('#555555')
          .width('100%')
          .padding(8)
      }
      .width('100%')
      .height(160)
      .backgroundColor('#F5F5F5')
      .borderRadius(8)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private refreshBindings(silent: boolean = false): void {
    const ids: string[] = listAllTemplateIds();
    const presentUKey: string = ukeySimulator.currentUKeyId();
    const infos: TemplateInfo[] = [];
    for (const id of ids) {
      const boundUKey: string = ukeySimulator.getBoundUKeyId(id) ?? '(none)';
      const rotatePending: boolean = ukey.shouldRotate(id);
      const m: KeyMaterial | null = loadKeys(id);
      if (m) {
        infos.push({
          templateId: id,
          templateIdHex: templateIdHex(id),
          seq: m.authenticatorSecretSeq.toString(),
          sharedKeyLen: m.sharedKey.length,
          authSecretLen: m.authenticatorSecret.length,
          intact: m.sharedKey.length === KEY_LEN && m.authenticatorSecret.length === KEY_LEN,
          boundUKey,
          rotatePending,
        });
        // best-effort zero: the raw key slices from loadKeys are no longer needed after
        // recording their lengths, wipe after use.
        m.sharedKey.fill(0);
        m.authenticatorSecret.fill(0);
      } else {
        infos.push({
          templateId: id,
          templateIdHex: templateIdHex(id),
          seq: '?',
          sharedKeyLen: 0,
          authSecretLen: 0,
          intact: false,
          boundUKey,
          rotatePending,
        });
      }
    }
    this.templates = infos;
    this.presentUKey = presentUKey;
    if (!silent) {
      const idList: string = infos.map((t: TemplateInfo) => t.templateId).join(', ');
      this.log(`Templates: ${infos.length > 0 ? idList : 'none'}`);
    }
  }

  private log(msg: string): void {
    hilog.info(DOMAIN, TAG, msg);
    const now: Date = new Date();
    const hh: string = String(now.getHours()).padStart(2, '0');
    const mm: string = String(now.getMinutes()).padStart(2, '0');
    const ss: string = String(now.getSeconds()).padStart(2, '0');
    const ts: string = `${hh}:${mm}:${ss}`;
    this.logText = `[${ts}] ${msg}\n${this.logText}`;
  }
}
