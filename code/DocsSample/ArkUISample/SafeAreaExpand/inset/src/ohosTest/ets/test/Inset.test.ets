/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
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

import { abilityDelegatorRegistry, Driver, ON } from '@kit.TestKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { describe, expect, it, Level } from '@ohos/hypium';

const DOMAIN = 0xF811;
const TAG = '[Sample_SafeAreaExpand]';
const CASE_PREFIX = 'SafeAreaExpandSystem_';
const WAIT_MS = 4000;

function log(caseName: string, step: string): void {
  hilog.info(DOMAIN, TAG, '%{public}s %{public}s', caseName, step);
}

function check(caseName: string, outcome: boolean, description: string): void {
  log(caseName, `${description}: ${outcome}`);
  expect(outcome).assertTrue();
}

export default function insetTest(): void {
  describe('SafeAreaInset', () => {
    /** Expand the edge action area and verify that the scroll area gets shorter. */
    it(CASE_PREFIX + 'ResizeInset_001', Level.LEVEL0, async () => {
      const caseName = CASE_PREFIX + 'ResizeInset_001';
      log(caseName, 'begin');
      await abilityDelegatorRegistry.getAbilityDelegator().startAbility({
        bundleName: abilityDelegatorRegistry.getArguments().bundleName,
        abilityName: 'InsetAbility'
      });
      const driver = Driver.create();
      const scroll = await driver.waitForComponent(ON.id('inset-scroll'), WAIT_MS);
      const toggle = await driver.waitForComponent(ON.id('toggle-details'), WAIT_MS);
      check(caseName, scroll !== null && toggle !== null, 'Scroll and edge action area are visible');
      const before = await scroll.getBounds();
      const label = await toggle.getText();
      await toggle.click();
      const expanded = await driver.waitForComponent(ON.id('inset-scroll'), WAIT_MS);
      const updated = await driver.waitForComponent(ON.id('toggle-details'), WAIT_MS);
      check(caseName, expanded !== null && updated !== null, 'Expanded scene is visible');
      const after = await expanded.getBounds();
      check(caseName, (await updated.getText()) !== label, 'Action label changed');
      check(caseName, after.bottom < before.bottom, 'Expanded inset reduced the Scroll bottom edge');
      await updated.click();
      log(caseName, 'end');
    });
  });
}
