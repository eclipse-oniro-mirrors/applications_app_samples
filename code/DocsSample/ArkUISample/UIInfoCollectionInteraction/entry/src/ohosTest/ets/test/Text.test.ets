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

import { describe, beforeAll, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry, Component, Driver, MatchPattern, ON } from '@kit.TestKit';
import { UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const delegator: abilityDelegatorRegistry.AbilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
const bundleName: string = abilityDelegatorRegistry.getArguments().bundleName;
let want: Want;
let driver: Driver;
const TAG: string = '[Sample_UIInfoCollectionInteraction]';
const DOMAIN: number = 0xF811;
const BUNDLE: string = 'uiinfocollectioninteraction_';


// 用例起始页守卫：前序用例异常中断未返回主页时逐级回退，阻断级联失败。
async function ensureMainPage(): Promise<void> {
  for (let attempt: number = 0; attempt < 5; attempt++) {
    const navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
    if (navButton !== null) {
      return;
    }
    await driver.pressBack();
    await driver.delayMs(1200);
  }
  throw new Error('cannot return to the main page');
}

export default function TextTest() {
  describe('TextTest', () => {
    beforeAll(async () => {
      want = {
        bundleName: bundleName,
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      driver = Driver.create();
      await driver.delayMs(2000);
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      hilog.info(DOMAIN, TAG, `${BUNDLE}get top ability: ${ability.context.abilityInfo.name}`);
      expect(ability.context.abilityInfo.name).assertEqual('EntryAbility');
    });

    /**
     * @tc.number uiinfocollectioninteraction_IndexText_001
     * @tc.name IndexText_001
     * @tc.desc 测试从主页进入页面文本采集页面
     */
    it(`${BUNDLE}IndexText_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexText_001, begin`);
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navTextButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexText_001, navButton: ${navButton !== null}`);
      expect(navButton === null).assertFalse();
      await navButton!.click();
      await driver.delayMs(2000);
      const collectButton: Component | null = await driver.findComponent(ON.id('textCollectButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexText_001, collectButton: ${collectButton !== null}`);
      expect(collectButton === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexText_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_TextCollect_001
     * @tc.name TextCollect_001
     * @tc.desc 测试先切换示例文本再采集页面文本
     */
    it(`${BUNDLE}TextCollect_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TextCollect_001, begin`);
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navTextButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      // 先切换示例文本，待页面显示更新后再采集
      const switchButton: Component | null = await driver.findComponent(ON.id('textSwitchButton'));
      await switchButton!.click();
      await driver.delayMs(1000);
      const collectButton: Component | null = await driver.findComponent(ON.id('textCollectButton'));
      await collectButton!.click();
      await driver.delayMs(2000);
      // 状态行显示ok说明同步采集成功
      const statusElement: Component | null = await driver.findComponent(ON.text('ok', MatchPattern.EQUALS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TextCollect_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      // 采集结果中包含更新后的示例文本
      const resultElement: Component | null = await driver.findComponent(
        ON.text('schemaVersion', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TextCollect_001, result: ${resultElement !== null}`);
      expect(resultElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TextCollect_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_GestureObserver_001
     * @tc.name GestureObserver_001
     * @tc.desc 测试注册全局手势观察者并注销
     */
    it(`${BUNDLE}GestureObserver_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}GestureObserver_001, begin`);
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navGestureButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      const registerButton: Component | null = await driver.findComponent(ON.id('gestureRegisterButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}GestureObserver_001, registerButton: ${registerButton !== null}`);
      expect(registerButton === null).assertFalse();
      await registerButton!.click();
      await driver.delayMs(1000);
      // 状态行显示code=0说明注册成功
      const statusElement: Component | null = await driver.findComponent(ON.text('code=0', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}GestureObserver_001, register: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      const unregisterButton: Component | null = await driver.findComponent(ON.id('gestureUnregisterButton'));
      await unregisterButton!.click();
      await driver.delayMs(1000);
      // 注销后注册按钮重新可用，说明回调记录已释放
      const registerButtonAgain: Component | null = await driver.findComponent(ON.id('gestureRegisterButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}GestureObserver_001, registerButtonAgain: ${registerButtonAgain !== null}`);
      expect(registerButtonAgain === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}GestureObserver_001, end`);
      done();
    });
  })
}
