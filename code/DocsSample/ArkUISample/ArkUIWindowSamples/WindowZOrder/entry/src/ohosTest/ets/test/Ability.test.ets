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

import hilog from '@ohos.hilog';
import { describe, it, expect } from '@ohos/hypium';
import { Driver, ON } from '@kit.TestKit';
import AbilityDelegatorRegistry from '@ohos.app.ability.abilityDelegatorRegistry';

const TAG = '[Sample_WindowZOrder]';
const DOMAIN = 0xFF00
const BUNDLE = 'WindowZOrder_';

export default function abilityTest() {

  describe('EntryAbilityTest', () => {
    /**
     * 打开应用
     */
    it(BUNDLE + 'StartAbility_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, BUNDLE + "StartAbility_001, begin");
      let driver = Driver.create();
      let abilityDelegator = AbilityDelegatorRegistry.getAbilityDelegator();
      try {
        await abilityDelegator.startAbility({
          bundleName: 'com.example.windowzorder',
          abilityName: 'EntryAbility'
        });
      } catch (exception) {
        hilog.error(DOMAIN, TAG, BUNDLE + `StartAbility_001 exception = ${JSON.stringify(exception)}`);
        expect().assertFail();
      }
      await driver.delayMs(1000);
      hilog.info(DOMAIN, TAG, BUNDLE + 'StartAbility_001 assert text: Set Topmost');
      await driver.assertComponentExist(ON.text('Set Topmost'));
      done();
      hilog.info(DOMAIN, TAG, BUNDLE + 'StartAbility_001 end');
    })

    /**
     * 点击Delete按钮，弹出确认删除操作的模态窗口
     */
    it(BUNDLE + 'ShowModalWindow_001', 0, async () => {
      hilog.info(DOMAIN, TAG, BUNDLE + "ShowModalWindow_001, begin");
      let driver = Driver.create();
      let clickBtn = await driver.findComponent(ON.text('Delete'));
      await clickBtn.click();
      await driver.delayMs(1000);
      hilog.info(DOMAIN, TAG, BUNDLE + 'ShowModalWindow_001 assert text: Are you sure you want to delete this item?');
      await driver.assertComponentExist(ON.text('Are you sure you want to delete this item?'));
      hilog.info(DOMAIN, TAG, BUNDLE + 'ShowModalWindow_001 end');
    })

    /**
     * 点击模态窗口中Cancel按钮，关闭模态窗口，主窗口恢复响应
     */
    it(BUNDLE + 'CloseModalWindow_001', 0, async () => {
      hilog.info(DOMAIN, TAG, BUNDLE + "CloseModalWindow_001, begin");
      let driver = Driver.create();
      let clickBtn = await driver.findComponent(ON.text('Cancel'));
      await clickBtn.click();
      await driver.delayMs(1000);
      hilog.info(DOMAIN, TAG, BUNDLE + 'CloseModalWindow_001 assert text: Set Topmost');
      await driver.assertComponentExist(ON.text('Set Topmost'));
      hilog.info(DOMAIN, TAG, BUNDLE + 'CloseModalWindow_001 end');
    })

  })
}
