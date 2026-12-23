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
import { abilityDelegatorRegistry, Component, Driver, MatchPattern, ON } from '@kit.TestKit';
import { Want } from '@kit.AbilityKit';
import BuildProfile from 'entry/BuildProfile';

const SELF_BUNDLE_NAME = 'com.example.menuuecdemo';
const SETTINGS_BUNDLE_NAME = 'com.ohos.settings';
const SETTINGS_ABILITY_NAME = 'com.ohos.settings.MainAbility';
const TEXT_PRIVACY = '隐私';
const TEXT_MENU_TITLE = 'UEC access demo';
const TEXT_BACK_BUTTON = 'click to back';
const WAIT_TIMEOUT_MS = 10000;
const DELAY_TIME_MS = 1000;

export default function UiExtensionAbilityAccess() {
  describe('UiExtensionAbilityAccess', () => {
    it('assertBundle_001', 0, () => {
      const currentBundle: string = BuildProfile.BUNDLE_NAME
      expect(currentBundle).assertEqual(SELF_BUNDLE_NAME);
    });
    /**
     * 本用例验证以下功能
     * 1. 验证UiExtensionAbility接入item能正常展示在隐私页面
     * 2. 验证接入item可以正常点击跳转
     * 3. 验证接入页面可以正常返回
     */
    it(`uiExtensionAbilityAccessTest_002`, 0, async () => {
      const delegator = abilityDelegatorRegistry.getAbilityDelegator();

      // 1. 启动设置
      const settingsWant: Want = {
        bundleName: SETTINGS_BUNDLE_NAME,
        abilityName: SETTINGS_ABILITY_NAME,
      };
      await delegator.startAbility(settingsWant);

      const driver: Driver = Driver.create();

      // 2. 等待设置主页加载完成，获取主页列表
      const homeScroll: Component | undefined = await driver.waitForComponent(ON.scrollable(true), WAIT_TIMEOUT_MS);
      expect(homeScroll !== undefined).message('设置主页列表未找到').assertTrue();
      if (homeScroll === undefined) {
        return;
      }
      const privacyItem: Component | undefined =
        await homeScroll.scrollSearch(ON.text(TEXT_PRIVACY, MatchPattern.CONTAINS));
      expect(privacyItem !== undefined).message('设置页隐私选项未找到').assertTrue();
      if (privacyItem === undefined) {
        return;
      }
      const privacyText: string = await privacyItem.getText();
      expect(privacyText).message('找到隐私相关文本').assertContain(TEXT_PRIVACY);
      await privacyItem.click();

      // 3. 等待隐私页面加载
      await driver.delayMs(DELAY_TIME_MS);

      const accessItem: Component | undefined =
        await driver.waitForComponent(ON.text(TEXT_MENU_TITLE), WAIT_TIMEOUT_MS);
      expect(accessItem !== undefined).message('隐私页面选项未找到接入item').assertTrue();
      if (accessItem === undefined) {
        return;
      }
      const accessText: string = await accessItem.getText();
      expect(accessText).message('找到接入item相关文本').assertEqual(TEXT_MENU_TITLE);
      // 4. 跳转接入页面
      await accessItem.click();

      const backButton: Component | undefined =
        await driver.waitForComponent(ON.text(TEXT_BACK_BUTTON), WAIT_TIMEOUT_MS);
      expect(backButton !== undefined).message('返回按钮未找到').assertTrue();
      if (backButton === undefined) {
        return;
      }
      const backText: string = await backButton.getText();
      expect(backText).message('找到返回按钮').assertEqual(TEXT_BACK_BUTTON);

      await backButton.click();
      await driver.delayMs(DELAY_TIME_MS);

      const privacyPageItem: Component | undefined =
        await driver.waitForComponent(ON.text(TEXT_MENU_TITLE), WAIT_TIMEOUT_MS);
      expect(privacyPageItem !== undefined).message('返回成功').assertTrue();
    });
  })
}
