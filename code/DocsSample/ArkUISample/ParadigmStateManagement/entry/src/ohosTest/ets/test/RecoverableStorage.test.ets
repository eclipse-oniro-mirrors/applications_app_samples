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
import { UIAbility, Want } from '@kit.AbilityKit';
import { abilityDelegatorRegistry, Driver, ON } from '@kit.TestKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { getResourceString } from './Ability.test';

const delegator: abilityDelegatorRegistry.AbilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
const bundleName = abilityDelegatorRegistry.getArguments().bundleName;

let want: Want;
const DOMAIN = 0x0000;

export default function recoverableStorageTest() {
  describe('recoverableStorageTest', () => {
    beforeAll(async () => {
      want = {
        bundleName: bundleName,
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      let driver = Driver.create();
      await driver.delayMs(1000);
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'get top ability');
      expect(ability.context.abilityInfo.name).assertEqual('EntryAbility');
    })

    /**
     * @tc.number     : recoverableStorage_RecoverableStorage_PlainObject
     * @tc.name       : recoverableStorage_RecoverableStorage_PlainObject
     * @tc.desc       : 连接普通类对象，输入框输入后可恢复状态变量draft的text随之更新
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it('recoverableStorage_RecoverableStorage_PlainObject', 0, async (done: Function) => {
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: TestRuntimeTask begin');
      const driver = Driver.create();
      await driver.delayMs(1000);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(1000);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_plain_object')));
      await text1.click();
      await driver.delayMs(1000);
      // 在输入框中输入文字，onChange回调修改draft.text，输入框显示输入的内容
      let input = await driver.findComponent(ON.type('TextInput'));
      await input.inputText('recover');
      await driver.delayMs(1000);
      expect(await input.getText()).assertEqual('recover');
      await driver.pressBack();
      await driver.delayMs(500);
      await driver.pressBack();
      await driver.delayMs(500);
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: recoverableStorage PlainObject end');
      done();
    })

    /**
     * @tc.number     : recoverableStorage_RecoverableStorage_ObservedObject
     * @tc.name       : recoverableStorage_RecoverableStorage_ObservedObject
     * @tc.desc       : 连接@Observed装饰的类对象，点击文本后count加1并刷新显示
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it('recoverableStorage_RecoverableStorage_ObservedObject', 0, async (done: Function) => {
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: TestRuntimeTask begin');
      const driver = Driver.create();
      await driver.delayMs(1000);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(1000);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_observed_object')));
      await text1.click();
      await driver.delayMs(1000);
      // 点击文本后cart.count加1，文本内容由count: 0变为count: 1
      const count = await driver.findComponent(ON.text('count: 0'));
      await count.click();
      await driver.delayMs(1000);
      const countAfter = await driver.findComponent(ON.text('count: 1'));
      expect(await countAfter.getText()).assertEqual('count: 1');
      await driver.pressBack();
      await driver.delayMs(500);
      await driver.pressBack();
      await driver.delayMs(500);
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: recoverableStorage ObservedObject end');
      done();
    })

    /**
     * @tc.number     : recoverableStorage_RecoverableStorage_ObservedV2Object
     * @tc.name       : recoverableStorage_RecoverableStorage_ObservedV2Object
     * @tc.desc       : 连接@ObservedV2装饰的类对象，输入框输入后@Trace属性title随之更新
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it('recoverableStorage_RecoverableStorage_ObservedV2Object', 0, async (done: Function) => {
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: TestRuntimeTask begin');
      const driver = Driver.create();
      await driver.delayMs(1000);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(1000);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_observed_v2_object')));
      await text1.click();
      await driver.delayMs(1000);
      // 在输入框中输入文字，onChange回调修改env.title，输入框显示输入的内容
      let input = await driver.findComponent(ON.type('TextInput'));
      await input.inputText('trace');
      await driver.delayMs(1000);
      expect(await input.getText()).assertEqual('trace');
      await driver.pressBack();
      await driver.delayMs(500);
      await driver.pressBack();
      await driver.delayMs(500);
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: recoverableStorage ObservedV2Object end');
      done();
    })

    /**
     * @tc.number     : recoverableStorage_RecoverableStorage_Container
     * @tc.name       : recoverableStorage_RecoverableStorage_Container
     * @tc.desc       : 连接容器类（Array）可恢复状态变量，点击按钮可向容器中添加元素
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it('recoverableStorage_RecoverableStorage_Container', 0, async (done: Function) => {
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: TestRuntimeTask begin');
      const driver = Driver.create();
      await driver.delayMs(1000);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(1000);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_container')));
      await text1.click();
      await driver.delayMs(1000);
      // 页面显示默认的容器元素item 1
      const first = await driver.findComponent(ON.text('item 1'));
      expect(await first.getText()).assertEqual('item 1');
      // 点击add item按钮向容器中添加元素，列表中显示新增的item 2
      const add = await driver.findComponent(ON.text('add item'));
      await add.click();
      await driver.delayMs(1000);
      const second = await driver.findComponent(ON.text('item 2'));
      expect(await second.getText()).assertEqual('item 2');
      await driver.pressBack();
      await driver.delayMs(500);
      await driver.pressBack();
      await driver.delayMs(500);
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: recoverableStorage Container end');
      done();
    })

    /**
     * @tc.number     : recoverableStorage_RecoverableStorage_NotifyOnError
     * @tc.name       : recoverableStorage_RecoverableStorage_NotifyOnError
     * @tc.desc       : 注册notifyOnError回调，页面显示超出150KB上限的数据长度
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it('recoverableStorage_RecoverableStorage_NotifyOnError', 0, async (done: Function) => {
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: TestRuntimeTask begin');
      const driver = Driver.create();
      await driver.delayMs(1000);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(1000);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_notify_on_error')));
      await text1.click();
      await driver.delayMs(1000);
      // aboutToAppear中构造200KB数据，页面显示数据长度204800
      const length = await driver.findComponent(ON.text('data length: 204800'));
      expect(await length.getText()).assertEqual('data length: 204800');
      await driver.pressBack();
      await driver.delayMs(500);
      await driver.pressBack();
      await driver.delayMs(500);
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'uitest: recoverableStorage NotifyOnError end');
      done();
    })
  })
}
