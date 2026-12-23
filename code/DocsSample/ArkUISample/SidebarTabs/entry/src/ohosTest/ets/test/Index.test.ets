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

import { describe, it, expect, beforeAll } from '@ohos/hypium';
import { abilityDelegatorRegistry, Driver, ON } from '@kit.TestKit';
import { UIAbility, Want } from '@kit.AbilityKit';
import hilog from '@ohos.hilog';

const delegator = abilityDelegatorRegistry.getAbilityDelegator();
let driver: Driver;
const DOMAIN = 0xF811;
const TAG = '[Sample_SidebarTabs]';
const BUNDLE = 'SidebarTabs_';

export default function SidebarTabsTest() {
  describe('SidebarTabsTest', () => {
    beforeAll(async () => {
      // 启动应用
      let want: Want = {
        bundleName: 'com.samples.sidebartabs',
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      driver = Driver.create();
      await driver.delayMs(1000);

      // 验证当前页面是否正确
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      hilog.info(DOMAIN, TAG, 'get top ability');
      hilog.info(DOMAIN, TAG, 'ability name = %{public}s', ability.context.abilityInfo.name);
      expect(ability.context.abilityInfo.name).assertEqual('EntryAbility');
    });

    /**
     * @tc.number LoadIndex_001
     * @tc.name test Load Index Page
     * @tc.desc 测试入口页加载是否成功
     */
    it(BUNDLE + 'LoadIndex_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, BUNDLE + "LoadIndex_001, begin");
      const title = await driver.findComponent(ON.id('index_title'));
      hilog.info(DOMAIN, TAG, 'title found: %{public}s', title === null ? 'null' : 'not null');
      expect(title === null).assertFalse();
      const sidebarButton = await driver.findComponent(ON.id('index_sidebar_tabs_button'));
      hilog.info(DOMAIN, TAG, 'sidebarButton found: %{public}s', sidebarButton === null ? 'null' : 'not null');
      expect(sidebarButton === null).assertFalse();
      const adaptiveButton = await driver.findComponent(ON.id('index_adaptive_sidebar_tabs_button'));
      hilog.info(DOMAIN, TAG, 'adaptiveButton found: %{public}s', adaptiveButton === null ? 'null' : 'not null');
      expect(adaptiveButton === null).assertFalse();
      hilog.info(DOMAIN, TAG, BUNDLE + "LoadIndex_001, end");
      done();
    });

    /**
     * @tc.number SidebarTabsPage_001
     * @tc.name test Navigate To SidebarTabsPage
     * @tc.desc 测试点击按钮跳转到固定侧边栏样式页面
     */
    it(BUNDLE + 'SidebarTabsPage_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, BUNDLE + "SidebarTabsPage_001, begin");
      const button = await driver.findComponent(ON.id('index_sidebar_tabs_button'));
      hilog.info(DOMAIN, TAG, 'sidebarTabs button found: %{public}s', button === null ? 'null' : 'not null');
      expect(button === null).assertFalse();
      await button.click();
      await driver.delayMs(1000);
      // 固定侧边栏页面加载后，TabContent 中应渲染出 Page1 文本，sidebarHeader 中应渲染出 Header 文本
      const page1 = await driver.findComponent(ON.text('Page1'));
      hilog.info(DOMAIN, TAG, 'SidebarTabsPage page1 found: %{public}s', page1 === null ? 'null' : 'not null');
      expect(page1 === null).assertFalse();
      const header = await driver.findComponent(ON.text('Header'));
      hilog.info(DOMAIN, TAG, 'header found: %{public}s', header === null ? 'null' : 'not null');
      expect(header === null).assertFalse();
      await driver.pressBack();
      await driver.delayMs(1000);
      hilog.info(DOMAIN, TAG, BUNDLE + "SidebarTabsPage_001, end");
      done();
    });

    /**
     * @tc.number AdaptiveSidebarTabsPage_001
     * @tc.name test Navigate To AdaptiveSidebarTabsPage
     * @tc.desc 测试点击按钮跳转到自适应侧边栏样式页面
     */
    it(BUNDLE + 'AdaptiveSidebarTabsPage_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, BUNDLE + "AdaptiveSidebarTabsPage_001, begin");
      const button = await driver.findComponent(ON.id('index_adaptive_sidebar_tabs_button'));
      hilog.info(DOMAIN, TAG, 'adaptiveTabs button found: %{public}s', button === null ? 'null' : 'not null');
      expect(button === null).assertFalse();
      await button.click();
      await driver.delayMs(1000);
      // 自适应侧边栏页面加载后，TabContent 中应渲染出 Page1 文本
      const page1 = await driver.findComponent(ON.text('Page1'));
      hilog.info(DOMAIN, TAG, 'AdaptiveSidebarTabsPage page1 found: %{public}s', page1 === null ? 'null' : 'not null');
      expect(page1 === null).assertFalse();
      await driver.pressBack();
      await driver.delayMs(1000);
      hilog.info(DOMAIN, TAG, BUNDLE + "AdaptiveSidebarTabsPage_001, end");
      done();
    });
  });
}
