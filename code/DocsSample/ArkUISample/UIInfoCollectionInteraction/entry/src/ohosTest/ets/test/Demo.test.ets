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
// 自动演示全流程（含等待页面变化与注入 setText）的观察窗口。
// 演示完成等待上限与轮询周期：快设备约5s即完成，慢设备到上限判失败。
const DEMO_WAIT_TIMEOUT_MS: number = 60000;
const DEMO_POLL_INTERVAL_MS: number = 500;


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

export default function DemoTest() {
  describe('DemoTest', () => {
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
     * @tc.number uiinfocollectioninteraction_IndexDemo_001
     * @tc.name IndexDemo_001
     * @tc.desc 测试从主页进入端到端自动演示页面
     */
    it(`${BUNDLE}IndexDemo_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexDemo_001, begin`);
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navDemoButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexDemo_001, navButton: ${navButton !== null}`);
      expect(navButton === null).assertFalse();
      await navButton!.click();
      await driver.delayMs(2000);
      // 开始按钮出现说明页面加载成功
      const startButton: Component | null = await driver.findComponent(ON.id('demoStartButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexDemo_001, startButton: ${startButton !== null}`);
      expect(startButton === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexDemo_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_AutoDemoRun_001
     * @tc.name AutoDemoRun_001
     * @tc.desc 测试一键自动演示：注入点击跳转、识别页面、注入setText、采集并重建
     */
    it(`${BUNDLE}AutoDemoRun_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}AutoDemoRun_001, begin`);
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navDemoButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      const startButton: Component | null = await driver.findComponent(ON.id('demoStartButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}AutoDemoRun_001, startButton: ${startButton !== null}`);
      expect(startButton === null).assertFalse();
      // 仅此一次人工操作：后续由特性接口自驱动。以重建输出面板（演示
      // 末步产物）为终态信号截止轮询，替代固定死等（快设备早退、慢设备到上限）。
      await startButton!.click();
      let rebuildOutput: Component | null = null;
      const deadline: number = Date.now() + DEMO_WAIT_TIMEOUT_MS;
      while (Date.now() < deadline) {
        rebuildOutput = await driver.findComponent(ON.id('rebuildOutput'));
        if (rebuildOutput !== null) {
          break;
        }
        await driver.delayMs(DEMO_POLL_INTERVAL_MS);
      }
      // 演示经注入点击跳转到舞台页：舞台页标识出现说明注入点击成功。
      const stageMark: Component | null = await driver.findComponent(ON.id('rebuildStageMark'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}AutoDemoRun_001, stageMark: ${stageMark !== null}`);
      expect(stageMark === null).assertFalse();
      // 重建输出面板出现说明原生节点已挂载（演示完成）。
      hilog.info(DOMAIN, TAG, `${BUNDLE}AutoDemoRun_001, rebuildOutput: ${rebuildOutput !== null}`);
      expect(rebuildOutput === null).assertFalse();
      // setText 已注入到目标输入框。
      const inputState: Component | null = await driver.findComponent(ON.id('demoInput'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}AutoDemoRun_001, demoInput: ${inputState !== null}`);
      expect(inputState === null).assertFalse();
      await driver.pressBack();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}AutoDemoRun_001, end`);
      done();
    });
  })
}
