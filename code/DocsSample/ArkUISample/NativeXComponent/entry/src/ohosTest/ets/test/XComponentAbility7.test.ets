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

import AbilityDelegatorRegistry from '@ohos.app.ability.abilityDelegatorRegistry';
import { describe, it, expect } from '@ohos/hypium';
import { Driver, ON } from '@ohos.UiTest';

const TAG = '[Sample_Native_XComponent]';

export default function abilityTest7() {

  describe('ActsAbilityTest7', () => {
    /**
     * 打开应用并进入ReportNodePath示例页面
     */
    it('StartAbility_001', 0, async (done: Function) => {
      console.info(TAG, 'StartAbility_001 begin');
      let driver = Driver.create();
      let abilityDelegator = AbilityDelegatorRegistry.getAbilityDelegator();
      try {
        await abilityDelegator.startAbility({
          bundleName: 'com.example.nativexcomponent',
          abilityName: 'EntryAbility'
        });
      } catch (exception) {
        console.info(TAG, `StartAbility_001 exception = ${JSON.stringify(exception)}`);
        expect().assertFail();
      }
      await driver.delayMs(1000);
      // 进入ReportNodePath示例
      await driver.assertComponentExist(ON.text('ReportNodePath'));
      let entryBtn = await driver.findComponent(ON.text('ReportNodePath'));
      await entryBtn.click();
      await driver.assertComponentExist(ON.text('点击此处进入'));
      entryBtn = await driver.findComponent(ON.text('点击此处进入'));
      await entryBtn.click();
      done();
      console.info(TAG, 'StartAbility_001 end');
    })

    /**
     * 调用OH_ArkUI_XComponent_ReportNodePath上报节点路径，验证接口调用结果
     */
    it('ReportNodePath_001', 2, async (done: Function) => {
      console.info(TAG, 'ReportNodePath_001 begin');
      let driver = Driver.create();
      await driver.assertComponentExist(ON.text('ReportNodePath Sample'));
      // 判断是否有Report Node Path按钮
      await driver.assertComponentExist(ON.text('Report Node Path'));
      let reportBtn = await driver.findComponent(ON.text('Report Node Path'));
      // 点击'Report Node Path'按钮上报节点路径
      await reportBtn.click();
      await driver.delayMs(1000);
      // 判断调用结果显示（成功或错误码）
      await driver.assertComponentExist(ON.text('report success'));
      done();
      console.info(TAG, 'ReportNodePath_001 end');
      await driver.pressBack();
      await driver.delayMs(1000);
    })
  })
}
