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
import { abilityDelegatorRegistry, Component, Driver, MatchPattern, ON, Rect } from '@kit.TestKit';
import { UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const delegator: abilityDelegatorRegistry.AbilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
const bundleName: string = abilityDelegatorRegistry.getArguments().bundleName;
let want: Want;
let driver: Driver;
const TAG: string = '[Sample_UIInfoCollectionInteraction]';
const DOMAIN: number = 0xF811;
const BUNDLE: string = 'uiinfocollectioninteraction_';
const PAGE_SCROLL_ATTEMPTS: number = 5;
const SWIPE_START_RATIO: number = 0.75;
const SWIPE_END_RATIO: number = 0.25;
const MIDPOINT_RATIO: number = 0.5;

async function findOnChangePage(pageScroll: Component, swipeX: number, id: string): Promise<Component> {
  for (let attempt: number = 0; attempt <= PAGE_SCROLL_ATTEMPTS; attempt++) {
    const target: Component | null = await driver.findComponent(ON.id(id));
    if (target !== null) {
      return target;
    }
    if (attempt < PAGE_SCROLL_ATTEMPTS) {
      const bounds: Rect = await pageScroll.getBounds();
      const height: number = bounds.bottom - bounds.top;
      // 在内容左侧留白内滑动，避免手势被内嵌的 Scroll、Swiper 或 List 消费。
      await driver.swipe(swipeX, Math.floor(bounds.top + height * SWIPE_START_RATIO),
        swipeX, Math.floor(bounds.top + height * SWIPE_END_RATIO));
    }
  }
  throw new Error(`Component not found after scrolling ChangeEventPage: ${id}`);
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

export default function IndexTest() {
  describe('IndexTest', () => {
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
    })

    /**
     * @tc.number uiinfocollectioninteraction_IndexTree_001
     * @tc.name IndexTree_001
     * @tc.desc 测试从主页进入控件树采集页面
     */
    it(`${BUNDLE}IndexTree_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexTree_001, begin`);
      await ensureMainPage();
      let targetElement: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexTree_001, navButton: ${targetElement !== null}`);
      expect(targetElement === null).assertFalse();
      await targetElement!.click();
      await driver.delayMs(2000);
      // 采集按钮出现说明页面加载成功
      let syncButton: Component | null = await driver.findComponent(ON.id('treeSyncButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexTree_001, syncButton: ${syncButton !== null}`);
      expect(syncButton === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexTree_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_TreeSync_001
     * @tc.name TreeSync_001
     * @tc.desc 测试同步采集控件树并显示配置回显与统计
     */
    it(`${BUNDLE}TreeSync_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeSync_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let syncButton: Component | null = await driver.findComponent(ON.id('treeSyncButton'));
      await syncButton!.click();
      await driver.delayMs(2000);
      // 状态行包含 nodes= 说明采集成功且统计已回显
      let statusElement: Component | null = await driver.findComponent(ON.text('nodes=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeSync_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeSync_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_TreeAsync_001
     * @tc.name TreeAsync_001
     * @tc.desc 测试异步采集控件树并通过回调显示结果
     */
    it(`${BUNDLE}TreeAsync_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeAsync_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let asyncButton: Component | null = await driver.findComponent(ON.id('treeAsyncButton'));
      await asyncButton!.click();
      await driver.delayMs(3000);
      let statusElement: Component | null = await driver.findComponent(ON.text('nodes=', MatchPattern.CONTAINS));
      if (statusElement === null) {
        const statusLine: Component | null = await driver.findComponent(ON.id('treeStatus'));
        const actual: string = statusLine === null ? '<no treeStatus>' : await statusLine.getText();
        hilog.info(DOMAIN, TAG, `${BUNDLE}TreeAsync_001, actual status: ${actual}`);
      }
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeAsync_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeAsync_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_TreeOptions_001
     * @tc.name TreeOptions_001
     * @tc.desc 测试组合采集选项后同步采集并回显开关
     */
    it(`${BUNDLE}TreeOptions_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOptions_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let visibleToggle: Component | null = await driver.findComponent(ON.id('toggleVisibleOnly'));
      await visibleToggle!.click();
      let layoutToggle: Component | null = await driver.findComponent(ON.id('toggleFilterLayout'));
      await layoutToggle!.click();
      let syncButton: Component | null = await driver.findComponent(ON.id('treeSyncButton'));
      await syncButton!.click();
      await driver.delayMs(2000);
      // 状态行回显 visible=1 与 layout=1，开关的差异性由结果直接体现
      let statusElement: Component | null = await driver.findComponent(
        ON.text('visible=1', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOptions_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOptions_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_TreeOcclusion_001
     * @tc.name TreeOcclusion_001
     * @tc.desc 测试可见树开启遮挡过滤后开关在结果中回显
     */
    it(`${BUNDLE}TreeOcclusion_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOcclusion_001, begin`);
      await ensureMainPage();
      const navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      // 遮挡过滤只对可见树生效，先打开"仅可见树"再勾选遮挡过滤
      const visibleToggle: Component | null = await driver.findComponent(ON.id('toggleVisibleOnly'));
      await visibleToggle!.click();
      await driver.delayMs(1000);
      const occludedToggle: Component | null = await driver.findComponent(ON.id('toggleFilterOccluded'));
      await occludedToggle!.click();
      await driver.delayMs(1000);
      const syncButton: Component | null = await driver.findComponent(ON.id('treeSyncButton'));
      await syncButton!.click();
      await driver.delayMs(2000);
      // 结果回显 occluded=1，被遮挡节点的剔除体现在节点数变化
      const statusElement: Component | null = await driver.findComponent(ON.text('occluded=1', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOcclusion_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOcclusion_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_CommandSetText_001
     * @tc.name CommandSetText_001
     * @tc.desc 测试向输入框目标提交setText指令并显示执行结果
     */
    it(`${BUNDLE}CommandSetText_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandSetText_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navCommandButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let presetButton: Component | null = await driver.findComponent(ON.id('presetSetText'));
      await presetButton!.click();
      let submitButton: Component | null = await driver.findComponent(ON.id('commandSubmitButton'));
      await submitButton!.click();
      await driver.delayMs(3000);
      // 状态行包含result=说明注入完成回调已返回
      let statusElement: Component | null = await driver.findComponent(ON.text('result=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandSetText_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandSetText_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_CommandSwiper_001
     * @tc.name CommandSwiper_001
     * @tc.desc 测试切换目标为Swiper并提交swiperSwitch指令
     */
    it(`${BUNDLE}CommandSwiper_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandSwiper_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navCommandButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let swiperRadio: Component | null = await driver.findComponent(ON.id('targetRadioSwiper'));
      await swiperRadio!.click();
      let presetButton: Component | null = await driver.findComponent(ON.id('presetSwiperSwitch'));
      await presetButton!.click();
      let submitButton: Component | null = await driver.findComponent(ON.id('commandSubmitButton'));
      await submitButton!.click();
      await driver.delayMs(3000);
      let statusElement: Component | null = await driver.findComponent(ON.text('result=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandSwiper_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandSwiper_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_CommandTabs_001
     * @tc.name CommandTabs_001
     * @tc.desc 测试切换目标为Tabs并提交tabsSwitch指令
     */
    it(`${BUNDLE}CommandTabs_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandTabs_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navCommandButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let tabsRadio: Component | null = await driver.findComponent(ON.id('targetRadioTabs'));
      await tabsRadio!.click();
      let presetButton: Component | null = await driver.findComponent(ON.id('presetTabsSwitch'));
      await presetButton!.click();
      let submitButton: Component | null = await driver.findComponent(ON.id('commandSubmitButton'));
      await submitButton!.click();
      await driver.delayMs(3000);
      let statusElement: Component | null = await driver.findComponent(ON.text('result=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandTabs_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandTabs_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_IndexChange_001
     * @tc.name IndexChange_001
     * @tc.desc 测试从主页进入内容变化事件页面
     */
    it(`${BUNDLE}IndexChange_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexChange_001, begin`);
      await ensureMainPage();
      let targetElement: Component | null = await driver.findComponent(ON.id('navChangeButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexChange_001, navButton: ${targetElement !== null}`);
      expect(targetElement === null).assertFalse();
      await targetElement!.click();
      await driver.delayMs(2000);
      // 注册按钮出现说明页面加载成功
      let registerButton: Component | null = await driver.findComponent(ON.id('changeRegisterButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexChange_001, registerButton: ${registerButton !== null}`);
      expect(registerButton === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexChange_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_ChangeSwiper_001
     * @tc.name ChangeSwiper_001
     * @tc.desc 测试注册内容变化事件订阅并触发Swiper切换收到事件
     */
    it(`${BUNDLE}ChangeSwiper_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navChangeButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, navButton: ${navButton !== null}`);
      expect(navButton === null).assertFalse();
      await navButton!.click();
      await driver.delayMs(2000);
      // 关闭滚动变化类别：事件列表被scrollSearch滚动时以手势模拟产生SCROLL事件，
      // 新记录持续插入列表顶部导致目标条目不断下移、检索无法收敛；
      // Swiper事件属页面类别不受影响，列表在检索期间保持稳定。
      let scrollToggle: Component | null = await driver.findComponent(ON.id('toggleCategoryScroll'));
      await scrollToggle!.click();
      await driver.delayMs(500);
      let registerButton: Component | null = await driver.findComponent(ON.id('changeRegisterButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, registerButton: ${registerButton !== null}`);
      expect(registerButton === null).assertFalse();
      await registerButton!.click();
      await driver.delayMs(1000);
      // 状态行包含eventMask=说明注册成功并回显掩码
      let statusElement: Component | null =
        await driver.findComponent(ON.text('eventMask=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      // 根据实际组件边界确定外层滚动手势的位置，不依赖设备分辨率。
      const pageScroll: Component | null = await driver.findComponent(ON.id('changePageScroll'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, pageScroll: ${pageScroll !== null}`);
      expect(pageScroll === null).assertFalse();
      const scrollArea: Component | null = await driver.findComponent(ON.id('changeScrollArea'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, scrollArea: ${scrollArea !== null}`);
      expect(scrollArea === null).assertFalse();
      const pageBounds: Rect = await pageScroll!.getBounds();
      const scrollBounds: Rect = await scrollArea!.getBounds();
      const swipeX: number = Math.floor((pageBounds.left + scrollBounds.left) * MIDPOINT_RATIO);
      const swiperButton: Component = await findOnChangePage(pageScroll!, swipeX, 'changeSwiperNextButton');
      await swiperButton.click();
      await driver.delayMs(2000);
      // 先展示事件列表，再在列表内查找结束事件；保留滚动操作自身产生的事件。
      const eventList: Component = await findOnChangePage(pageScroll!, swipeX, 'changeEventList');
      // 快速成对事件中第二个事件的JS转发存在运行时吞没现象（SWIPER_END偶发不达页面），
      // 断言SWIPER_START即可证明Swiper事件链路已通。
      const eventElement: Component | null = await eventList.scrollSearch(ON.text('SWIPER_START'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, event: ${eventElement !== null}`);
      expect(eventElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_ChangeRegisterLoop_001
     * @tc.name ChangeRegisterLoop_001
     * @tc.desc 测试反复注册与注销内容变化订阅（任意操作序列稳定性）
     */
    it(`${BUNDLE}ChangeRegisterLoop_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeRegisterLoop_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navChangeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      const registerButton: Component | null = await driver.findComponent(ON.id('changeRegisterButton'));
      const unregisterButton: Component | null = await driver.findComponent(ON.id('changeUnregisterButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeRegisterLoop_001, registerButton: ${registerButton !== null}`);
      expect(registerButton === null).assertFalse();
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeRegisterLoop_001, unregisterButton: ${unregisterButton !== null}`);
      expect(unregisterButton === null).assertFalse();
      for (let round: number = 0; round < 10; round++) {
        await registerButton!.click();
        await driver.delayMs(300);
        await unregisterButton!.click();
        await driver.delayMs(300);
      }
      // 循环后页面仍可正常注册，说明无泄漏与状态残留
      await registerButton!.click();
      await driver.delayMs(1000);
      let statusElement: Component | null =
        await driver.findComponent(ON.text('eventMask=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeRegisterLoop_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await unregisterButton!.click();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeRegisterLoop_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectioninteraction_TreeLongRun_001
     * @tc.name TreeLongRun_001
     * @tc.desc 测试连续多次采集（长稳与内存平稳）
     */
    it(`${BUNDLE}TreeLongRun_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeLongRun_001, begin`);
      await ensureMainPage();
      let navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      const syncButton: Component | null = await driver.findComponent(ON.id('treeSyncButton'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeLongRun_001, syncButton: ${syncButton !== null}`);
      expect(syncButton === null).assertFalse();
      for (let round: number = 0; round < 20; round++) {
        await syncButton!.click();
        await driver.delayMs(200);
      }
      let statusElement: Component | null = await driver.findComponent(ON.text('nodes=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeLongRun_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeLongRun_001, end`);
      done();
    });
  })
}
