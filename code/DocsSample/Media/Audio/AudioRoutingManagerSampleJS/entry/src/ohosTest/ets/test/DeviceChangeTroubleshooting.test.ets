/*
* Copyright (C) 2026 Huawei Device Co., Ltd.
* Licensed under the Apache License, Version 2.0 (the "License");
* you may not use this file except in compliance with the License.
* You may obtain a copy of the License at
*
* http://www.apache.org/licenses/LICENSE-2.0
*
* Unless required by applicable law or agreed to in writing, software
* distributed under the License is distributed on an "AS IS" BASIS,
* WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
* See the License for the specific language governing permissions and
* limitations under the License.
*/

import { describe, beforeAll, beforeEach, afterEach, it, expect, Level } from '@ohos/hypium';
import { Component, Driver, ON } from '@ohos.UiTest';
import abilityDelegatorRegistry from '@ohos.app.ability.abilityDelegatorRegistry';

const driver = Driver.create();
const PAGE = '音频输出设备变化回调排查';
const QUERY = '查询音频流和输出设备';
const CANCEL = '在当前渲染器取消';
const STOP = '停止并清理监听';
const SCROLL_ID = 'deviceChangeScroll';
const LOG_ID = 'deviceChangeLog';
const TIMEOUT = 5000;
let previousLogs: string = '';

async function button(label: string): Promise<Component> {
  try {
    const scroll = await driver.waitForComponent(ON.id(SCROLL_ID), TIMEOUT);
    const target = await scroll.scrollSearch(ON.text(label));
    if (!target) {
      throw new Error('找不到按钮：' + label);
    }
    return target;
  } catch (err) {
    throw new Error('定位按钮“' + label + '”失败：' + (err as Error).message);
  }
}

// 日志按时间倒序排列。只检查本次操作新增的日志，避免旧记录造成误判。
async function operate(label: string, expected: string): Promise<string> {
  try {
    const target = await button(label);
    expect(await target.isEnabled()).assertTrue();
    await target.click();
    const scroll = await driver.waitForComponent(ON.id(SCROLL_ID), TIMEOUT);
    await scroll.scrollToBottom();
    const deadline = Date.now() + TIMEOUT;
    while (Date.now() < deadline) {
      const log = await driver.findComponent(ON.id(LOG_ID));
      if (log) {
        const text = await log.getText();
        const added = text.substring(0, text.length - previousLogs.length);
        if (added.includes('操作失败')) {
          throw new Error(added);
        }
        if (added.includes(expected)) {
          previousLogs = text;
          return added;
        }
      }
      await driver.delayMs(150);
    }
    throw new Error(label + '：未收到预期日志 ' + expected);
  } catch (err) {
    throw new Error('执行操作“' + label + '”失败：' + (err as Error).message);
  }
}

function streamId(logs: string): string {
  const match = logs.match(/音频流 ID：(\d+)，输出设备 ID：(\d+)/);
  if (!match) {
    throw new Error('缺少音频流或输出设备 ID：' + logs);
  }
  return match[1];
}

async function play(): Promise<string> {
  const logs = await operate('播放或切换并注册监听', '输出设备 ID：');
  const id = streamId(logs);
  expect(logs).assertContain('注册监听，音频流 ID：' + id + '\n');
  return id;
}

export default function deviceChangeTroubleshootingTest() {
  describe('DeviceChangeTroubleshootingTest', () => {
    beforeAll(async () => {
      await abilityDelegatorRegistry.getAbilityDelegator().startAbility({
        bundleName: 'com.example.myapplication',
        abilityName: 'EntryAbility'
      });
    });

    beforeEach(async () => {
      previousLogs = '';
      const entry = await driver.waitForComponent(ON.text(PAGE), TIMEOUT);
      await entry.click();
      const page = await driver.waitForComponent(ON.id(SCROLL_ID), TIMEOUT);
      expect(!!page).assertTrue();
    });

    afterEach(async () => {
      if (await driver.findComponent(ON.id(SCROLL_ID))) {
        await driver.pressBack();
        await driver.waitForComponent(ON.text('Index'), TIMEOUT);
      }
    });

    /**
     * @tc.number DeviceChangeTroubleshooting_SwitchRenderer_0001
     * @tc.name DeviceChangeTroubleshooting_SwitchRenderer_0001
     * @tc.desc Verify that each new stream has its own registration
     * @tc.size MediumTest
     * @tc.type Function
     * @tc.level Level 1
     */
    it('DeviceChangeTroubleshooting_SwitchRenderer_0001', Level.LEVEL1, async () => {
      const first = await play();
      const second = await play();
      expect(first === second).assertFalse();
    });

    /**
     * @tc.number DeviceChangeTroubleshooting_MissingSubscription_0001
     * @tc.name DeviceChangeTroubleshooting_MissingSubscription_0001
     * @tc.desc Switch streams without registering the replacement
     * @tc.size MediumTest
     * @tc.type Function
     * @tc.level Level 1
     */
    it('DeviceChangeTroubleshooting_MissingSubscription_0001', Level.LEVEL1, async () => {
      const first = await play();
      const logs = await operate('反例：切换后不注册', '新渲染器未注册监听');
      expect(streamId(logs) === first).assertFalse();
      expect(await (await button(CANCEL)).isEnabled()).assertFalse();
    });

    /**
     * @tc.number DeviceChangeTroubleshooting_IdleRenderer_0001
     * @tc.name DeviceChangeTroubleshooting_IdleRenderer_0001
     * @tc.desc Register on an idle renderer without starting playback
     * @tc.size MediumTest
     * @tc.type Function
     * @tc.level Level 1
     */
    it('DeviceChangeTroubleshooting_IdleRenderer_0001', Level.LEVEL1, async () => {
      await operate('反例：监听未播放的音频流', '已监听未播放的音频流');
      expect(await (await button(QUERY)).isEnabled()).assertFalse();
    });

    /**
     * @tc.number DeviceChangeTroubleshooting_Connection_0001
     * @tc.name DeviceChangeTroubleshooting_Connection_0001
     * @tc.desc Switch from playback to connection monitoring
     * @tc.size MediumTest
     * @tc.type Function
     * @tc.level Level 1
     */
    it('DeviceChangeTroubleshooting_Connection_0001', Level.LEVEL1, async () => {
      await play();
      await operate('监听输出设备连接状态', '已监听输出设备连接状态');
      expect(await (await button(QUERY)).isEnabled()).assertFalse();
    });

    /**
     * @tc.number DeviceChangeTroubleshooting_OtherRenderer_0001
     * @tc.name DeviceChangeTroubleshooting_OtherRenderer_0001
     * @tc.desc Check that cancelling on a new renderer leaves the original active
     * @tc.size MediumTest
     * @tc.type Function
     * @tc.level Level 1
     */
    it('DeviceChangeTroubleshooting_OtherRenderer_0001', Level.LEVEL1, async () => {
      const first = await play();
      const logs = await operate('反例：在新渲染器取消', '当前渲染器的监听未取消');
      const other = logs.split('新渲染器的音频流 ID：')[1].split('\n')[0];
      expect(other.length > 0 && other !== first).assertTrue();
      expect(await (await button(CANCEL)).isEnabled()).assertTrue();
      expect(streamId(await operate(QUERY, '输出设备 ID：'))).assertEqual(first);
    });

    /**
     * @tc.number DeviceChangeTroubleshooting_CurrentRenderer_0001
     * @tc.name DeviceChangeTroubleshooting_CurrentRenderer_0001
     * @tc.desc Check that cancelling on the current renderer preserves playback
     * @tc.size MediumTest
     * @tc.type Function
     * @tc.level Level 1
     */
    it('DeviceChangeTroubleshooting_CurrentRenderer_0001', Level.LEVEL1, async () => {
      const first = await play();
      await operate(CANCEL, '已取消当前渲染器的监听');
      expect(await (await button(CANCEL)).isEnabled()).assertFalse();
      expect(streamId(await operate(QUERY, '输出设备 ID：'))).assertEqual(first);
    });

    /**
     * @tc.number DeviceChangeTroubleshooting_Stop_0001
     * @tc.name DeviceChangeTroubleshooting_Stop_0001
     * @tc.desc Clean up playback and connection monitoring
     * @tc.size MediumTest
     * @tc.type Function
     * @tc.level Level 1
     */
    it('DeviceChangeTroubleshooting_Stop_0001', Level.LEVEL1, async () => {
      await play();
      await operate(STOP, '已停止并清理监听');
      expect(await (await button(QUERY)).isEnabled()).assertFalse();
      await operate('监听输出设备连接状态', '已监听输出设备连接状态');
      await operate(STOP, '已停止并清理监听');
      expect(await (await button(CANCEL)).isEnabled()).assertFalse();
    });
  });
}
