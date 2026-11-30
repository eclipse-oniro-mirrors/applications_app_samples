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

import { abilityDelegatorRegistry, Component, Driver, ON } from '@kit.TestKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { afterAll, beforeAll, describe, expect, it, Level } from '@ohos/hypium';

const DOMAIN = 0xF811;
const TAG = '[Sample_SafeAreaExpand]';
const CASE_PREFIX = 'SafeAreaExpand_';
const WAIT_MS = 2000;
const ROTATION_WAIT_MS = 500;

interface SceneCheck {
  page: string;
  id: string;
}

const SCENES: SceneCheck[] = [
  { page: 'Background', id: 'background-toggle' },
  { page: 'VideoArea', id: 'playback-toggle' },
  { page: 'SystemArea', id: 'system-toggle' },
  { page: 'AdjacentArea', id: 'toggle-gap' },
  { page: 'NavigationBars', id: 'navigation-map' },
  { page: 'TabsArea', id: 'route-tabs' },
  { page: 'CustomTabs', id: 'custom-explore' },
  { page: 'Rolling', id: 'chat-list' },
  { page: 'DynamicBar', id: 'dynamic-scroll' },
  { page: 'Columns', id: 'map-toggle' },
  { page: 'Rotation', id: 'window-size' }
];

function log(caseName: string, step: string): void {
  hilog.info(DOMAIN, TAG, '%{public}s %{public}s', caseName, step);
}

function check(caseName: string, outcome: boolean, description: string): void {
  log(caseName, `${description}: ${outcome}`);
  expect(outcome).assertTrue();
}

async function requireComponent(driver: Driver, id: string, caseName: string): Promise<Component> {
  try {
    const component = await driver.waitForComponent(ON.id(id), WAIT_MS);
    check(caseName, component !== null, `Component ${id} exists`);
    return component;
  } catch (error) {
    log(caseName, (error as Error).message);
    throw new Error((error as Error).message);
  }
}

async function openScene(driver: Driver, scene: SceneCheck, caseName: string): Promise<void> {
  try {
    const list = await requireComponent(driver, 'scene-list', caseName);
    const target = ON.id(`scenes/${scene.page}`);
    const button = await driver.findComponent(target) ?? await list.scrollSearch(target);
    check(caseName, button !== null, `Launch button for ${scene.page}`);
    await button.click();
    await requireComponent(driver, scene.id, caseName);
  } catch (error) {
    log(caseName, (error as Error).message);
    throw new Error((error as Error).message);
  }
}

export default function safeAreaExpandTest(): void {
  describe('SafeAreaExpand', () => {
    let rotatedWindow: window.Window | undefined;
    afterAll(async () => {
      if (rotatedWindow) {
        await rotatedWindow.setPreferredOrientation(window.Orientation.AUTO_ROTATION);
      }
    });
    beforeAll(async () => {
      await abilityDelegatorRegistry.getAbilityDelegator().startAbility({
        bundleName: abilityDelegatorRegistry.getArguments().bundleName,
        abilityName: 'EntryAbility'
      });
    });

    // Exercise one route per case so slow page loads cannot time out the whole traversal.
    for (const scene of SCENES) {
      const caseName = `${CASE_PREFIX}Open${scene.page}_001`;
      it(caseName, Level.LEVEL0, async () => {
        log(caseName, 'begin');
        const driver = Driver.create();
        await openScene(driver, scene, caseName);
        await driver.pressBack();
        await requireComponent(driver, 'scene-list', caseName);
        log(caseName, 'end');
      });
    }

    /** Toggle system-area layout extension while preserving the button's vertical position. */
    it(CASE_PREFIX + 'SystemArea_002', Level.LEVEL0, async () => {
      const caseName = CASE_PREFIX + 'SystemArea_002';
      log(caseName, 'begin');
      const driver = Driver.create();
      await openScene(driver, { page: 'SystemArea', id: 'system-toggle' }, caseName);
      const toggle = await requireComponent(driver, 'system-toggle', caseName);
      const label = await toggle.getText();
      const before = await toggle.getBounds();
      await toggle.click();
      const updated = await requireComponent(driver, 'system-toggle', caseName);
      const after = await updated.getBounds();
      check(caseName, (await updated.getText()) !== label, 'Toggle label changed');
      check(caseName, before.top === after.top && before.bottom === after.bottom, 'Button vertical bounds unchanged');
      await driver.pressBack();
      log(caseName, 'end');
    });

    /** Switch the scroll clip area without resizing the List. */
    it(CASE_PREFIX + 'ChatClipping_003', Level.LEVEL0, async () => {
      const caseName = CASE_PREFIX + 'ChatClipping_003';
      log(caseName, 'begin');
      const driver = Driver.create();
      await openScene(driver, { page: 'Rolling', id: 'chat-list' }, caseName);
      const list = await requireComponent(driver, 'chat-list', caseName);
      const before = await list.getBounds();
      const toggle = await requireComponent(driver, 'clip-toggle', caseName);
      const label = await toggle.getText();
      await toggle.click();
      const updated = await requireComponent(driver, 'clip-toggle', caseName);
      const after = await (await requireComponent(driver, 'chat-list', caseName)).getBounds();
      check(caseName, (await updated.getText()) !== label, 'Clip label changed');
      check(caseName, before.left === after.left && before.right === after.right &&
        before.top === after.top && before.bottom === after.bottom, 'List bounds unchanged');
      await driver.pressBack();
      log(caseName, 'end');
    });

    /** Change the demo window's orientation and verify that its reported safe content size changes. */
    it(CASE_PREFIX + 'Rotation_004', Level.LEVEL0, async () => {
      const caseName = CASE_PREFIX + 'Rotation_004';
      log(caseName, 'begin');
      const driver = Driver.create();
      await openScene(driver, { page: 'Rotation', id: 'window-size' }, caseName);
      const ability = await abilityDelegatorRegistry.getAbilityDelegator().getCurrentTopAbility();
      const sampleWindow = await window.getLastWindow(ability.context);
      const before = sampleWindow.getWindowProperties().windowRect;
      const firstSize = await (await requireComponent(driver, 'window-size', caseName)).getText();
      const portrait = before.width < before.height;
      rotatedWindow = sampleWindow;
      await sampleWindow.setPreferredOrientation(portrait ? window.Orientation.LANDSCAPE : window.Orientation.PORTRAIT);
      await driver.delayMs(ROTATION_WAIT_MS);
      const after = sampleWindow.getWindowProperties().windowRect;
      const nextSize = await (await requireComponent(driver, 'window-size', caseName)).getText();
      log(caseName, `Window ${before.width} × ${before.height} → ${after.width} × ${after.height}`);
      log(caseName, `Visible viewport ${firstSize} → ${nextSize}`);
      check(caseName, portrait ? after.width > after.height : after.width < after.height, 'Window rotated');
      check(caseName, firstSize !== nextSize, 'Reported content size changed');
      await driver.pressBack();
      await requireComponent(driver, 'scene-list', caseName);
      log(caseName, 'end');
    });

    /** Expand the dynamic bottom bar and verify that safeAreaPadding shrinks the Scroll bottom edge. */
    it(CASE_PREFIX + 'DynamicBar_005', Level.LEVEL0, async () => {
      const caseName = CASE_PREFIX + 'DynamicBar_005';
      log(caseName, 'begin');
      const driver = Driver.create();
      await openScene(driver, { page: 'DynamicBar', id: 'dynamic-scroll' }, caseName);
      const scroll = await requireComponent(driver, 'dynamic-scroll', caseName);
      const toggle = await requireComponent(driver, 'toggle-details', caseName);
      const before = await scroll.getBounds();
      const label = await toggle.getText();
      await toggle.click();
      await driver.delayMs(300);
      const updated = await requireComponent(driver, 'toggle-details', caseName);
      const after = await (await requireComponent(driver, 'dynamic-scroll', caseName)).getBounds();
      check(caseName, (await updated.getText()) !== label, 'Action label changed');
      check(caseName, after.bottom < before.bottom, 'Expanded bar reduced the Scroll bottom edge');
      await updated.click();
      await driver.pressBack();
      log(caseName, 'end');
    });
  });
}
