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
import { abilityDelegatorRegistry, Driver, MatchPattern, ON } from '@kit.TestKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { getResourceString } from './Ability.test';

const TAG = '[Sample_ParadigmStateManagement]';
const DOMAIN = 0xF811;
const BUNDLE = 'ParadigmStateManagement_';
// 短暂等待页面响应的时间，单位ms
const SHORT_DELAY_MS = 500;
// 等待页面加载完成的时间，单位ms
const LONG_DELAY_MS = 1000;
// 应用退后台后等待系统存盘的时间，单位ms
const BACKGROUND_DELAY_MS = 3000;

const delegator: abilityDelegatorRegistry.AbilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
const bundleName = abilityDelegatorRegistry.getArguments().bundleName;

let want: Want;

export default function recoverableStorageTest() {
  describe('recoverableStorageTest', () => {
    beforeAll(async () => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}beforeAll called`);
      want = {
        bundleName: bundleName,
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      let driver = Driver.create();
      await driver.delayMs(LONG_DELAY_MS);
      const ability: UIAbility = await delegator.getCurrentTopAbility();
      const abilityName = ability.context.abilityInfo.name;
      hilog.info(DOMAIN, TAG, 'assertEqual params, abilityName: %{public}s', abilityName);
      expect(abilityName).assertEqual('EntryAbility');
    })

    /**
     * @tc.number     : ParadigmStateManagement_RecoverableStoragePlainObject_001
     * @tc.name       : ParadigmStateManagement_RecoverableStoragePlainObject_001
     * @tc.desc       : 连接普通类对象，输入框输入后可恢复状态变量draft的text随之更新
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it(BUNDLE + 'RecoverableStoragePlainObject_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStoragePlainObject_001 begin`);
      const driver = Driver.create();
      await driver.delayMs(LONG_DELAY_MS);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(LONG_DELAY_MS);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_plain_object')));
      await text1.click();
      await driver.delayMs(LONG_DELAY_MS);
      // 在输入框中输入文字，onChange回调修改draft.text，输入框显示输入的内容
      const input = await driver.findComponent(ON.type('TextInput'));
      await input.inputText('recover');
      await driver.delayMs(LONG_DELAY_MS);
      const inputText = await input.getText();
      hilog.info(DOMAIN, TAG, 'assertEqual params, inputText: %{public}s', inputText);
      expect(inputText).assertEqual('recover');
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStoragePlainObject_001 end`);
      done();
    })

    /**
     * @tc.number     : ParadigmStateManagement_RecoverableStorageObservedObject_001
     * @tc.name       : ParadigmStateManagement_RecoverableStorageObservedObject_001
     * @tc.desc       : 连接@Observed装饰的类对象，点击文本后count加1并刷新显示
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it(BUNDLE + 'RecoverableStorageObservedObject_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStorageObservedObject_001 begin`);
      const driver = Driver.create();
      await driver.delayMs(LONG_DELAY_MS);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(LONG_DELAY_MS);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_observed_object')));
      await text1.click();
      await driver.delayMs(LONG_DELAY_MS);
      // 点击文本后cart.count加1，文本内容由count: 0变为count: 1
      const count = await driver.findComponent(ON.text('count: 0'));
      await count.click();
      await driver.delayMs(LONG_DELAY_MS);
      const countAfter = await driver.findComponent(ON.text('count: 1'));
      const countText = await countAfter.getText();
      hilog.info(DOMAIN, TAG, 'assertEqual params, countText: %{public}s', countText);
      expect(countText).assertEqual('count: 1');
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStorageObservedObject_001 end`);
      done();
    })

    /**
     * @tc.number     : ParadigmStateManagement_RecoverableStorageObservedV2Object_001
     * @tc.name       : ParadigmStateManagement_RecoverableStorageObservedV2Object_001
     * @tc.desc       : 连接@ObservedV2装饰的类对象，输入框输入后@Trace属性title随之更新
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it(BUNDLE + 'RecoverableStorageObservedV2Object_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStorageObservedV2Object_001 begin`);
      const driver = Driver.create();
      await driver.delayMs(LONG_DELAY_MS);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(LONG_DELAY_MS);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_observed_v2_object')));
      await text1.click();
      await driver.delayMs(LONG_DELAY_MS);
      // 在输入框中输入文字，onChange回调修改env.title，输入框显示输入的内容
      const input = await driver.findComponent(ON.type('TextInput'));
      await input.inputText('trace');
      await driver.delayMs(LONG_DELAY_MS);
      const inputText = await input.getText();
      hilog.info(DOMAIN, TAG, 'assertEqual params, inputText: %{public}s', inputText);
      expect(inputText).assertEqual('trace');
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStorageObservedV2Object_001 end`);
      done();
    })

    /**
     * @tc.number     : ParadigmStateManagement_RecoverableStorageContainer_001
     * @tc.name       : ParadigmStateManagement_RecoverableStorageContainer_001
     * @tc.desc       : 连接容器类（Array）可恢复状态变量，点击按钮可向容器中添加元素
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it(BUNDLE + 'RecoverableStorageContainer_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStorageContainer_001 begin`);
      const driver = Driver.create();
      await driver.delayMs(LONG_DELAY_MS);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(LONG_DELAY_MS);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_container')));
      await text1.click();
      await driver.delayMs(LONG_DELAY_MS);
      // 页面显示默认的容器元素item 1
      const first = await driver.findComponent(ON.text('item 1'));
      const firstText = await first.getText();
      hilog.info(DOMAIN, TAG, 'assertEqual params, firstText: %{public}s', firstText);
      expect(firstText).assertEqual('item 1');
      // 点击add item按钮向容器中添加元素，列表中显示新增的item 2
      const add = await driver.findComponent(ON.text('add item'));
      await add.click();
      await driver.delayMs(LONG_DELAY_MS);
      const second = await driver.findComponent(ON.text('item 2'));
      const secondText = await second.getText();
      hilog.info(DOMAIN, TAG, 'assertEqual params, secondText: %{public}s', secondText);
      expect(secondText).assertEqual('item 2');
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStorageContainer_001 end`);
      done();
    })

    /**
     * @tc.number     : ParadigmStateManagement_RecoverableStorageNotifyOnError_001
     * @tc.name       : ParadigmStateManagement_RecoverableStorageNotifyOnError_001
     * @tc.desc       : 注册notifyOnError回调，页面显示超出150KB上限的数据长度
     * @tc.level      : Level 1
     * @tc.size       : MediumTest
     * @tc.type       : Function
     */
    it(BUNDLE + 'RecoverableStorageNotifyOnError_001', 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStorageNotifyOnError_001 begin`);
      const driver = Driver.create();
      await driver.delayMs(LONG_DELAY_MS);
      const text = await driver.findComponent(ON.text(await getResourceString('recoverable_storage')));
      await text.click();
      await driver.delayMs(LONG_DELAY_MS);
      const text1 =
        await driver.findComponent(ON.text(await getResourceString('recoverable_storage_notify_on_error')));
      await text1.click();
      await driver.delayMs(LONG_DELAY_MS);
      // aboutToAppear中构造200KB数据，页面显示数据长度204800
      const length = await driver.findComponent(ON.text('data length: 204800'));
      const lengthText = await length.getText();
      hilog.info(DOMAIN, TAG, 'assertEqual params, lengthText: %{public}s', lengthText);
      expect(lengthText).assertEqual('data length: 204800');
      // 应用退后台触发保存，超出上限的数据保存失败，notifyOnError回调被调用并将上报信息显示在界面上
      await driver.pressHome();
      await driver.delayMs(BACKGROUND_DELAY_MS);
      await delegator.startAbility(want);
      await driver.delayMs(LONG_DELAY_MS);
      const called = await driver.findComponent(ON.text('notifyOnError: reason=', MatchPattern.STARTS_WITH));
      const calledText = await called.getText();
      hilog.info(DOMAIN, TAG, 'assertContain params, calledText: %{public}s', calledText);
      expect(calledText).assertContain('notifyOnError: reason=');
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      await driver.pressBack();
      await driver.delayMs(SHORT_DELAY_MS);
      hilog.info(DOMAIN, TAG, `${BUNDLE}RecoverableStorageNotifyOnError_001 end`);
      done();
    })
  })
}
