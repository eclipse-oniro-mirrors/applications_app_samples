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

import { describe, beforeAll, beforeEach, afterEach, afterAll, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry, Driver, MatchPattern, ON } from '@kit.TestKit';
import { UIAbility, Want } from '@kit.AbilityKit';

const delegator: abilityDelegatorRegistry.AbilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
const bundleName = abilityDelegatorRegistry.getArguments().bundleName;
async function verifyErrorScenarios(driver: Driver, entryText: string): Promise<void> {
  const entryButton = await driver.findComponent(ON.text(entryText));
  await entryButton.click();
  await driver.delayMs(1000);

  const offlineBtn = await driver.findComponent(ON.text('断网失败'));
  await offlineBtn.click();
  await driver.delayMs(1000);
  const offlineTip = await driver.findComponent(ON.text('网络连接失败', MatchPattern.CONTAINS));
  expect(offlineTip !== null).assertTrue();
  const offlineCode = await driver.findComponent(ON.text('网络错误码：-104', MatchPattern.CONTAINS));
  expect(offlineCode !== null).assertTrue();

  const authBtn = await driver.findComponent(ON.text('登录失效'));
  await authBtn.click();
  await driver.delayMs(1000);
  const authTip = await driver.findComponent(ON.text('登录态已过期', MatchPattern.CONTAINS));
  expect(authTip !== null).assertTrue();
  const authCode = await driver.findComponent(ON.text('自定义错误码：1001', MatchPattern.CONTAINS));
  expect(authCode !== null).assertTrue();

  const blockedBtn = await driver.findComponent(ON.text('风控拦截'));
  await blockedBtn.click();
  await driver.delayMs(1000);
  const blockedTip = await driver.findComponent(ON.text('风控策略拦截', MatchPattern.CONTAINS));
  expect(blockedTip !== null).assertTrue();
  const blockedCode = await driver.findComponent(ON.text('自定义错误码：1002', MatchPattern.CONTAINS));
  expect(blockedCode !== null).assertTrue();

  await driver.pressBack();
  await driver.delayMs(1000);
}

export default function abilityTest() {
  describe('ActsAbilityTest', () => {
    // Defines a test suite. Two parameters are supported: test suite name and test suite function.
    beforeAll(() => {
      // Presets an action, which is performed only once before all test cases of the test suite start.
      // This API supports only one parameter: preset action function.
    })
    beforeEach(() => {
      // Presets an action, which is performed before each unit test case starts.
      // The number of execution times is the same as the number of test cases defined by **it**.
      // This API supports only one parameter: preset action function.
    })
    afterEach(() => {
      // Presets a clear action, which is performed after each unit test case ends.
      // The number of execution times is the same as the number of test cases defined by **it**.
      // This API supports only one parameter: clear action function.
    })
    afterAll(() => {
      // Presets a clear action, which is performed after all test cases of the test suite end.
      // This API supports only one parameter: clear action function.
    })
        
    /*
     * 打开应用，点击 SchemeHandlerArkts 按钮
     * 拦截Web组件发出的请求，并为被拦截的请求提供自定义的响应头以及响应体。
     */    
    it('SchemeHandlerArkts', 0, async (done: Function) => {
      console.info('uitest: SchemeHandlerArkts begin');
      const want: Want = {
        bundleName: bundleName,
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      const driver = Driver.create();
      await driver.delayMs(1000);
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      console.info('get top ability');
      expect(ability.context.abilityInfo.name).assertEqual('EntryAbility');
      await driver.delayMs(1000);

      const button1 = await driver.findComponent(ON.text('SchemeHandlerArkts'));
      await button1.click();
      await driver.delayMs(1000);

      const web1 = await driver.findComponent(ON.type('Web'));
      let src: string = await web1.getText();
      expect(src).assertContain('www.example.com');

      await driver.pressBack();
      await driver.delayMs(1000);
      console.info('uitest: SchemeHandlerArkts end');
      done();
    });

    /*
     * 打开应用，点击 SchemeHandlerNdk 按钮
     */   
    it('SchemeHandlerNdk', 0, async (done: Function) => {
      console.info('uitest: SchemeHandlerNdk begin');
      const want: Want = {
        bundleName: bundleName,
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      const driver = Driver.create();
      await driver.delayMs(1000);
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      console.info('get top ability');
      expect(ability.context.abilityInfo.name).assertEqual('EntryAbility');
      await driver.delayMs(1000);

      const button1 = await driver.findComponent(ON.text('SchemeHandlerNdk'));
      await button1.click();
      await driver.delayMs(1000);

      const web1 = await driver.findComponent(ON.type('Web'));
      let src: string = await web1.getText();
      expect(src).assertContain('test.html');

      await driver.pressBack();
      await driver.delayMs(1000);
      await driver.pressBack();
      await driver.delayMs(1000);
      console.info('uitest: SchemeHandlerNdk end');
      done();
    });

    /*
     * 打开应用，点击 SchemeHandlerErrorArkts 按钮
     * 依次验证断网失败、登录失效(1001)、风控拦截(1002)三种业务错误码透传场景。
     */
    it('SchemeHandlerErrorArkts', 0, async (done: Function) => {
      console.info('uitest: SchemeHandlerErrorArkts begin');
      const want: Want = {
        bundleName: bundleName,
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      const driver = Driver.create();
      await driver.delayMs(1000);
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      expect(ability.context.abilityInfo.name).assertEqual('EntryAbility');
      await driver.delayMs(500);

      await verifyErrorScenarios(driver, 'SchemeHandlerErrorArkts');
      console.info('uitest: SchemeHandlerErrorArkts end');
      done();
    });

    /*
     * 打开应用，点击 SchemeHandlerErrorNdk 按钮
     * 依次验证Native侧断网失败、登录失效(1001)、风控拦截(1002)三种业务错误码透传场景。
     */
    it('SchemeHandlerErrorNdk', 0, async (done: Function) => {
      console.info('uitest: SchemeHandlerErrorNdk begin');
      const want: Want = {
        bundleName: bundleName,
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      const driver = Driver.create();
      await driver.delayMs(1000);
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      expect(ability.context.abilityInfo.name).assertEqual('EntryAbility');
      await driver.delayMs(500);

      await verifyErrorScenarios(driver, 'SchemeHandlerErrorNdk');
      console.info('uitest: SchemeHandlerErrorNdk end');
      done();
    });
  })
}

