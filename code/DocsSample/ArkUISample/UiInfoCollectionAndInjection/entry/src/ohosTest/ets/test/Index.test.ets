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
const TAG: string = '[Sample_UiInfoCollectionAndInjection]';
const DOMAIN: number = 0xF811;
const BUNDLE: string = 'uiinfocollectionandinjection_';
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
      const bounds = await pageScroll.getBounds();
      const height: number = bounds.bottom - bounds.top;
      // 在内容左侧留白内滑动，避免手势被内嵌的 Scroll、Swiper 或 List 消费。
      await driver.swipe(swipeX, Math.floor(bounds.top + height * SWIPE_START_RATIO),
        swipeX, Math.floor(bounds.top + height * SWIPE_END_RATIO));
    }
  }
  throw new Error(`Component not found after scrolling ChangeEventPage: ${id}`);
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
     * @tc.number uiinfocollectionandinjection_IndexTree_001
     * @tc.name IndexTree_001
     * @tc.desc 测试从主页进入控件树采集页面
     */
    it(`${BUNDLE}IndexTree_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexTree_001, begin`);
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
     * @tc.number uiinfocollectionandinjection_TreeSync_001
     * @tc.name TreeSync_001
     * @tc.desc 测试同步采集控件树并显示解析结果
     */
    it(`${BUNDLE}TreeSync_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeSync_001, begin`);
      let navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let syncButton: Component | null = await driver.findComponent(ON.id('treeSyncButton'));
      await syncButton!.click();
      await driver.delayMs(2000);
      // 状态行包含schema=说明采集与解析成功
      let statusElement: Component | null = await driver.findComponent(ON.text('schema=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeSync_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeSync_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectionandinjection_TreeAsync_001
     * @tc.name TreeAsync_001
     * @tc.desc 测试异步采集控件树并通过回调显示结果
     */
    it(`${BUNDLE}TreeAsync_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeAsync_001, begin`);
      let navButton: Component | null = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      let asyncButton: Component | null = await driver.findComponent(ON.id('treeAsyncButton'));
      await asyncButton!.click();
      await driver.delayMs(3000);
      let statusElement: Component | null = await driver.findComponent(ON.text('schema=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeAsync_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeAsync_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectionandinjection_TreeOptions_001
     * @tc.name TreeOptions_001
     * @tc.desc 测试组合采集选项后同步采集
     */
    it(`${BUNDLE}TreeOptions_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOptions_001, begin`);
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
      let statusElement: Component | null = await driver.findComponent(ON.text('schema=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOptions_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}TreeOptions_001, end`);
      done();
    });

    /**
     * @tc.number uiinfocollectionandinjection_TreeOcclusion_001
     * @tc.name TreeOcclusion_001
     * @tc.desc 测试可见树开启遮挡过滤后被完全覆盖的节点从结果中剔除
     */
    it(BUNDLE + 'TreeOcclusion_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, BUNDLE + 'TreeOcclusion_001, begin');
      let navButton = await driver.findComponent(ON.id('navTreeButton'));
      await navButton!.click();
      await driver.delayMs(2000);
      // 遮挡过滤只对可见树生效，先打开"仅可见树"再勾选遮挡过滤
      let visibleToggle = await driver.findComponent(ON.id('toggleVisibleOnly'));
      await visibleToggle!.click();
      await driver.delayMs(1000);
      let occludedToggle = await driver.findComponent(ON.id('toggleFilterOccluded'));
      await occludedToggle!.click();
      await driver.delayMs(1000);
      let syncButton = await driver.findComponent(ON.id('treeSyncButton'));
      await syncButton!.click();
      await driver.delayMs(2000);
      // 被不透明层完全覆盖的演示节点应被剔除，状态行显示occluded=false
      let statusElement = await driver.findComponent(ON.text('occluded=false', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, BUNDLE + 'TreeOcclusion_001, status: ' + (statusElement !== null));
      expect(statusElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, BUNDLE + 'TreeOcclusion_001, end');
      done();
    });

    /**
     * @tc.number uiinfocollectionandinjection_CommandSetText_001
     * @tc.name CommandSetText_001
     * @tc.desc 测试向输入框目标提交setText指令并显示执行结果
     */
    it(`${BUNDLE}CommandSetText_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandSetText_001, begin`);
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
     * @tc.number uiinfocollectionandinjection_CommandSwiper_001
     * @tc.name CommandSwiper_001
     * @tc.desc 测试切换目标为Swiper并提交swiperSwitch指令
     */
    it(`${BUNDLE}CommandSwiper_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandSwiper_001, begin`);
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
     * @tc.number uiinfocollectionandinjection_CommandTabs_001
     * @tc.name CommandTabs_001
     * @tc.desc 测试切换目标为Tabs并提交tabsSwitch指令
     */
    it(`${BUNDLE}CommandTabs_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}CommandTabs_001, begin`);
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
     * @tc.number uiinfocollectionandinjection_IndexChange_001
     * @tc.name IndexChange_001
     * @tc.desc 测试从主页进入内容变化事件页面
     */
    it(`${BUNDLE}IndexChange_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}IndexChange_001, begin`);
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
     * @tc.number uiinfocollectionandinjection_ChangeSwiper_001
     * @tc.name ChangeSwiper_001
     * @tc.desc 测试注册内容变化事件订阅并触发Swiper切换收到事件
     */
    it(`${BUNDLE}ChangeSwiper_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, begin`);
      let navButton: Component | null = await driver.findComponent(ON.id('navChangeButton'));
      expect(navButton === null).assertFalse();
      await navButton!.click();
      await driver.delayMs(2000);
      let registerButton: Component | null = await driver.findComponent(ON.id('changeRegisterButton'));
      expect(registerButton === null).assertFalse();
      await registerButton!.click();
      await driver.delayMs(1000);
      // 状态行包含subscriptionId=说明注册成功
      let statusElement: Component | null =
        await driver.findComponent(ON.text('subscriptionId=', MatchPattern.CONTAINS));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, status: ${statusElement !== null}`);
      expect(statusElement === null).assertFalse();
      // 根据实际组件边界确定外层滚动手势的位置，不依赖设备分辨率。
      const pageScroll: Component | null = await driver.findComponent(ON.id('changePageScroll'));
      expect(pageScroll === null).assertFalse();
      const scrollArea: Component | null = await driver.findComponent(ON.id('changeScrollArea'));
      expect(scrollArea === null).assertFalse();
      const pageBounds = await pageScroll!.getBounds();
      const scrollBounds = await scrollArea!.getBounds();
      const swipeX: number = Math.floor((pageBounds.left + scrollBounds.left) * MIDPOINT_RATIO);
      const swiperButton: Component = await findOnChangePage(pageScroll!, swipeX, 'changeSwiperNextButton');
      await swiperButton.click();
      await driver.delayMs(2000);
      // 先展示事件列表，再在列表内查找结束事件；保留滚动操作自身产生的事件。
      const eventList: Component = await findOnChangePage(pageScroll!, swipeX, 'changeEventList');
      const eventElement: Component | null = await eventList.scrollSearch(ON.text('SWIPER_END'));
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, event: ${eventElement !== null}`);
      expect(eventElement === null).assertFalse();
      await driver.pressBack();
      hilog.info(DOMAIN, TAG, `${BUNDLE}ChangeSwiper_001, end`);
      done();
    });
  })
}
