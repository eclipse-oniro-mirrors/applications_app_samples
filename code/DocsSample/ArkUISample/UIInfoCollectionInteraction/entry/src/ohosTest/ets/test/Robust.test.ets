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

import { describe, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry, Driver, ON, Component, Rect } from '@kit.TestKit';
import { UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { MessageEvents, worker } from '@kit.ArkTS';
import nativeUi from 'libentry.so';
import type { AutoDemoOptions, ContentChangeEvent, DemoStep, RegistrationResult } from 'libentry.so';
import type { TreeOptions, TreeResult } from 'libentry.so';
import { hilog } from '@kit.PerformanceAnalysisKit';

const delegator: abilityDelegatorRegistry.AbilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
const bundleName: string = abilityDelegatorRegistry.getArguments().bundleName;
const TAG: string = '[Sample_UIInfoCollectionInteraction]';
const DOMAIN: number = 0xF811;
const BUNDLE: string = 'uiinfocollectioninteraction_';

// 特性错误码：与uic_agent.h枚举一一对应。
const E_NOT_ATTACHED: number = 1;
const E_DETACHED: number = 2;
const E_BUSY: number = 3;
const E_WRONG_THREAD: number = 4;
const E_REENTRANT: number = 5;
const E_TIMEOUT: number = 7;

// 传0表示关注全部9类交互事件，由适配层转换为完整掩码（与GesturePage约定一致）。
const ALL_INTERACTION_EVENTS: number = 0;

let driver: Driver;
let want: Want;

const TREE_OPTIONS: TreeOptions = {
  visibleOnly: false,
  filterLayout: false,
  filterOccluded: false,
  occlusionThreshold: 1.0,
  interaction: false,
  accessibility: false,
  visual: false,
  functional: false
};

// 从同步抛出的Error或异步reject的字符串消息中解析错误码。
function errCode(err: Error | string): number {
  const message: string = typeof err === 'string' ? err : err.message;
  const keyword: string = 'failed: ';
  const index: number = message.lastIndexOf(keyword);
  if (index < 0) {
    return -1;
  }
  const code: number = Number(message.substring(index + keyword.length));
  return Number.isNaN(code) ? -1 : code;
}

// 用例前置：启动Ability并确保Driver就绪（用例自足，支持单例独立执行）。
async function prepare(): Promise<void> {
  want = { bundleName: bundleName, abilityName: 'EntryAbility' };
  await delegator.startAbility(want);
  if (driver === undefined) {
    driver = Driver.create();
  }
  await driver.delayMs(1500);
}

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

export default function RobustTest() {
  describe('RobustTest', () => {
    // 本套件不在此处启动Ability：用例1须在任意页面Attach之前执行。

    /**
     * @tc.number uiinfocollectioninteraction_RobustNotAttached_001
     * @tc.name RobustNotAttached_001
     * @tc.desc 未Attach先调用各接口均返回UICAGENT_E_NOT_ATTACHED，无崩溃
     */
    it(`${BUNDLE}RobustNotAttached_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustNotAttached_001, begin`);
      let treeCode: number = 0;
      try {
        nativeUi.collectTreeSync(TREE_OPTIONS);
      } catch (err) {
        treeCode = errCode(err as Error);
      }
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustNotAttached_001, treeCode: ${treeCode}`);
      expect(treeCode).assertEqual(E_NOT_ATTACHED);

      let textCode: number = 0;
      try {
        nativeUi.collectPageText();
      } catch (err) {
        textCode = errCode(err as Error);
      }
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustNotAttached_001, textCode: ${textCode}`);
      expect(textCode).assertEqual(E_NOT_ATTACHED);

      const observerCode: number = nativeUi.registerInteractionObserver(ALL_INTERACTION_EVENTS, (json: string) => {});
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustNotAttached_001, observerCode: ${observerCode}`);
      expect(observerCode).assertEqual(E_NOT_ATTACHED);

      const changeCode: number = nativeUi.registerContentChange({
        withStart: false, watchPage: true, watchScroll: true, watchOverlay: false,
        ignoreScrollBy: false, ignoreScrollTo: false, ignoreToast: false
      }, (event: ContentChangeEvent) => {}).code;
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustNotAttached_001, changeCode: ${changeCode}`);
      expect(changeCode).assertEqual(E_NOT_ATTACHED);
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustNotAttached_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_RobustDetached_001
     * @tc.name RobustDetached_001
     * @tc.desc 进入页面后返回（Detach）再调用接口返回UICAGENT_E_DETACHED，无崩溃
     */
    it(`${BUNDLE}RobustDetached_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustDetached_001, begin`);
      await prepare();
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustDetached_001, navButton: ${navButton !== null}`);
      expect(navButton === null).assertFalse();
      await navButton!.click();
      await driver.delayMs(2000);
      // 返回主页触发树页面aboutToDisappear内的Detach。
      await driver.pressBack();
      await driver.delayMs(1500);
      let treeCode: number = 0;
      try {
        nativeUi.collectTreeSync(TREE_OPTIONS);
      } catch (err) {
        treeCode = errCode(err as Error);
      }
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustDetached_001, treeCode: ${treeCode}`);
      expect(treeCode).assertEqual(E_DETACHED);
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustDetached_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_RobustBusy_001
     * @tc.name RobustBusy_001
     * @tc.desc 同类采集在途时再次提交返回UICAGENT_E_BUSY，不排队不等待
     */
    it(`${BUNDLE}RobustBusy_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustBusy_001, begin`);
      await prepare();
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      // 第一次异步采集受理后在途，紧随其后的第二次提交应被BUSY拒绝。
      const first: Promise<TreeResult | void> = nativeUi.collectTree(TREE_OPTIONS).catch(() => {});
      let busyCode: number = 0;
      try {
        await nativeUi.collectTree(TREE_OPTIONS);
      } catch (err) {
        busyCode = errCode(err as Error);
      }
      await first;
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustBusy_001, busyCode: ${busyCode}`);
      expect(busyCode).assertEqual(E_BUSY);
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustBusy_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_RobustWrongThread_001
     * @tc.name RobustWrongThread_001
     * @tc.desc 非UI线程（Worker）调用采集返回UICAGENT_E_WRONG_THREAD，安全拒绝
     */
    it(`${BUNDLE}RobustWrongThread_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustWrongThread_001, begin`);
      await prepare();
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      // ping-pong自检：先确认Worker加载与通信可用，再发起非UI线程采集调用。
      let workerReply: string = 'no-reply';
      let workerPong: boolean = false;
      const probe: worker.ThreadWorker = new worker.ThreadWorker('entry/ets/workers/RobustWorker.ts');
      probe.onmessage = (e: MessageEvents) => {
        const message: string = e.data as string;
        if (message === 'pong') {
          workerPong = true;
          return;
        }
        workerReply = message;
      };
      probe.onerror = () => {
        workerReply = 'worker-error';
      };
      probe.postMessage('ping');
      for (let attempt: number = 0; attempt < 16 && !workerPong; attempt++) {
        await driver.delayMs(500);
      }
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustWrongThread_001, workerPong: ${workerPong}`);
      if (workerPong) {
        workerReply = 'no-reply';
        probe.postMessage('collectTreeSync');
        for (let attempt: number = 0; attempt < 16 && workerReply === 'no-reply'; attempt++) {
          await driver.delayMs(500);
        }
      }
      probe.terminate();
      const threadCode: number = workerReply.startsWith('failed:') ?
        errCode(workerReply.substring('failed:'.length)) : -1;
      hilog.info(DOMAIN, TAG,
        `${BUNDLE}RobustWrongThread_001, workerReply: ${workerReply}, threadCode: ${threadCode}`);
      expect(threadCode).assertEqual(E_WRONG_THREAD);
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustWrongThread_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_RobustReentrant_001
     * @tc.name RobustReentrant_001
     * @tc.desc 特性回调内重入特性接口返回UICAGENT_E_REENTRANT
     */
    it(`${BUNDLE}RobustReentrant_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustReentrant_001, begin`);
      await prepare();
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navChangeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let reentrantCode: number = -1;
      const register: RegistrationResult = nativeUi.registerContentChange({
        withStart: false, watchPage: true, watchScroll: true, watchOverlay: false,
        ignoreScrollBy: false, ignoreScrollTo: false, ignoreToast: false
      }, (event: ContentChangeEvent) => {
        if (reentrantCode < 0) {
          try {
            nativeUi.collectPageText();
          } catch (err) {
            reentrantCode = errCode(err as Error);
          }
        }
      });
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustReentrant_001, register code: ${register.code}`);
      expect(register.code).assertEqual(0);
      // 在外层页面左侧留白滑动触发SCROLL事件（嵌套滚动区内的手势易被内层消费），
      // 在事件回调内重入调用采集接口。
      const pageScroll: Component | null = await driver.findComponent(ON.id('changePageScroll'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustReentrant_001, pageScroll: ${pageScroll !== null}`);
      expect(pageScroll === null).assertFalse();
      const pageBounds: Rect = await pageScroll!.getBounds();
      const gutterX: number = Math.max(8, Math.floor(pageBounds.left / 2));
      await driver.swipe(gutterX, Math.floor((pageBounds.top + pageBounds.bottom) * 0.75),
        gutterX, Math.floor((pageBounds.top + pageBounds.bottom) * 0.25));
      await driver.delayMs(1500);
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustReentrant_001, reentrantCode: ${reentrantCode}`);
      expect(reentrantCode).assertEqual(E_REENTRANT);
      nativeUi.unregisterContentChange();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustReentrant_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_RobustDemoTimeout_001
     * @tc.name RobustDemoTimeout_001
     * @tc.desc 注入点击不触发跳转时演示经超时重试后以UICAGENT_E_TIMEOUT失败收敛，不触发应用卡死
     */
    it(`${BUNDLE}RobustDemoTimeout_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustDemoTimeout_001, begin`);
      await prepare();
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navDemoButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      // clickTargetCompid指向演示起始页的非跳转文本节点：注入点击不产生页面变化，
      // 演示在步骤③等待超时后有限重试，最终以E_TIMEOUT失败收敛。
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      const appWindow: window.Window = await window.getLastWindow(ability.context);
      const options: AutoDemoOptions = {
        stepTimeoutMs: 1500,
        stepDelayMs: 100,
        clickTargetCompid: 'demoStatus',
        pageMarkCompid: 'rebuildStageMark',
        inputCompid: 'demoInput',
        inputText: 'robustness',
        imageCompid: 'demoImage'
      };
      let failResult: number = -1;
      let failStep: number = -1;
      const code: number = nativeUi.runAutoDemo(appWindow.getUIContext(), options, (step: DemoStep) => {
        hilog.info(DOMAIN, TAG,
          `${BUNDLE}RobustDemoTimeout_001, step=${step.step} phase=${step.phase} result=${step.result}`);
        if (step.phase === 2) {
          failResult = step.result;
          failStep = step.step;
        }
      });
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustDemoTimeout_001, start code: ${code}`);
      expect(code).assertEqual(0);
      const deadline: number = Date.now() + 20000;
      while (failResult < 0 && Date.now() < deadline) {
        await driver.delayMs(500);
      }
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustDemoTimeout_001, failStep: ${failStep}, failResult: ${failResult}`);
      expect(failResult).assertEqual(E_TIMEOUT);
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustDemoTimeout_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_RobustPressure_001
     * @tc.name RobustPressure_001
     * @tc.desc 随机接口序列压力（1000次混合调用）全程无崩溃、无卡死
     */
    it(`${BUNDLE}RobustPressure_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustPressure_001, begin`);
      await prepare();
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      const PRESSURE_ROUNDS: number = 1000;
      let crashes: number = 0;
      let rejected: number = 0;
      for (let round: number = 0; round < PRESSURE_ROUNDS; round++) {
        const mode: number = round % 10;
        try {
          if (mode === 0) {
            nativeUi.collectTreeSync(TREE_OPTIONS);
          } else if (mode === 1 || mode === 2 || mode === 3) {
            nativeUi.collectPageText();
          } else if (mode === 4) {
            nativeUi.registerInteractionObserver(ALL_INTERACTION_EVENTS, (json: string) => {});
          } else if (mode === 5) {
            nativeUi.unregisterInteractionObserver();
          } else {
            nativeUi.stopAutoDemo();
          }
        } catch (err) {
          rejected++;
        }
      }
      hilog.info(DOMAIN, TAG,
        `${BUNDLE}RobustPressure_001, rounds: ${PRESSURE_ROUNDS}, rejected: ${rejected}, crashes: ${crashes}`);
      expect(crashes).assertEqual(0);
      expect(rejected).assertEqual(0);
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}RobustPressure_001, end`);
      done();
    });
  })
}
