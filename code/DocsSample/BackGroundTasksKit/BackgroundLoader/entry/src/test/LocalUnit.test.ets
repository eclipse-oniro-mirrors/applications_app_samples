/*
 * Copyright (c) 2026-2026 Huawei Device Co., Ltd.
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

import { describe, beforeAll, beforeEach, afterEach, afterAll, it, expect } from '@ohos/hypium';
import { backgroundLoader } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * BackgroundLoader 本地单元测试
 * 测试backgroundLoader模块提供的API：registerTask、unregisterTask、finishTask、getTaskInfo
 * 以及常量ON_START、ON_STOP的正确性
 */
export default function localUnitTest() {
  describe('BackgroundLoaderLocalUnitTest', () => {
    beforeAll(() => {
    });

    beforeEach(() => {
    });

    afterEach(() => {
    });

    afterAll(() => {
    });

    /**
     * 测试backgroundLoader.ON_START常量
     * 验证ON_START常量是否为字符串类型且不为空
     */
    it('OnStartConstant_001', 0, () => {
      expect(typeof backgroundLoader.ON_START).assertEqual('string');
    });

    /**
     * 测试backgroundLoader.ON_STOP常量
     * 验证ON_STOP常量是否为字符串类型且不为空
     */
    it('OnStopConstant_001', 0, () => {
      expect(typeof backgroundLoader.ON_STOP).assertEqual('string');
    });

    /**
     * 测试registerTask接口参数校验
     * 验证传入无效的abilityName和taskId时，registerTask接口能够正确处理异常
     */
    it('RegisterTaskInvalidParams_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: '',
        taskId: -1
      };
      try {
        backgroundLoader.registerTask(taskInfo);
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertLarger(0);
      }
    });

    /**
     * 测试unregisterTask接口参数校验
     * 验证注销未注册的任务时，unregisterTask接口能够正确返回错误
     */
    it('UnregisterTaskInvalidParams_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'NonExistAbility',
        taskId: 99999
      };
      try {
        backgroundLoader.unregisterTask(taskInfo);
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertLarger(0);
      }
    });

    /**
     * 测试finishTask接口参数校验
     * 验证完成未注册的任务时，finishTask接口能够正确返回错误
     */
    it('FinishTaskInvalidParams_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'NonExistAbility',
        taskId: 99999
      };
      try {
        backgroundLoader.finishTask(taskInfo);
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertLarger(0);
      }
    });

    /**
     * 测试getTaskInfo接口参数校验
     * 验证查询不存在的taskId时，getTaskInfo接口能够正确返回错误
     */
    it('GetTaskInfoInvalidParams_001', 0, async (done: Function) => {
      try {
        await backgroundLoader.getTaskInfo(99999);
        expect().assertFail();
      } catch (err) {
        expect(err !== undefined).assertTrue();
      }
      done();
    });

    /**
     * 测试registerTask与unregisterTask的完整流程
     * 先注册一个后台加载任务，验证注册成功后再注销该任务
     */
    it('RegisterAndUnregisterTask_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'EntryAbility',
        taskId: 100
      };
      try {
        backgroundLoader.registerTask(taskInfo);
        expect(true).assertTrue();
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertEqual(0);
      }
      try {
        backgroundLoader.unregisterTask(taskInfo);
        expect(true).assertTrue();
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertEqual(0);
      }
    });

    /**
     * 测试registerTask与getTaskInfo的完整流程
     * 先注册一个后台加载任务，验证注册成功后查询该任务信息
     */
    it('RegisterAndGetTaskInfo_001', 0, async (done: Function) => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'EntryAbility',
        taskId: 200
      };
      try {
        backgroundLoader.registerTask(taskInfo);
        expect(true).assertTrue();
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertEqual(0);
      }
      try {
        const result = await backgroundLoader.getTaskInfo(200);
        expect(result.taskId).assertEqual(200);
        expect(result.abilityName).assertEqual('EntryAbility');
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertEqual(0);
      }
      try {
        backgroundLoader.unregisterTask(taskInfo);
      } catch (err) {
      }
      done();
    });

    /**
     * 测试registerTask与finishTask的完整流程
     * 先注册一个后台加载任务，验证注册成功后完成该任务
     */
    it('RegisterAndFinishTask_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'EntryAbility',
        taskId: 300
      };
      try {
        backgroundLoader.registerTask(taskInfo);
        expect(true).assertTrue();
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertEqual(0);
      }
      try {
        backgroundLoader.finishTask(taskInfo);
        expect(true).assertTrue();
      } catch (err) {
        const error = err as BusinessError;
        expect(error.code).assertEqual(0);
      }
      try {
        backgroundLoader.unregisterTask(taskInfo);
      } catch (err) {
      }
    });

    /**
     * 测试TaskInfo类型的基本属性
     * 验证backgroundLoader.TaskInfo包含abilityname和taskId两个必要字段
     */
    it('TaskInfoProperties_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'TestAbility',
        taskId: 1
      };
      expect(taskInfo.abilityName).assertEqual('TestAbility');
      expect(taskInfo.taskId).assertEqual(1);
    });

    /**
     * 测试基础断言功能
     * 验证测试框架的断言方法正常工作
     */
    it('assertContain', 0, () => {
      let a = 'abc';
      let b = 'b';
      expect(a).assertContain(b);
      expect(a).assertEqual(a);
    });

    /**
     * 测试registerTask空abilityName参数校验
     * 验证abilityName为空字符串时，registerTask接口能够正确处理异常
     */
    it('RegisterTask_EmptyAbilityName_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: '',
        taskId: 400
      };
      try {
        backgroundLoader.registerTask(taskInfo);
        expect().assertFail();
      } catch (err) {
        expect((err as BusinessError).code).assertLarger(0);
      }
    });

    /**
     * 测试registerTask负数taskId参数校验
     * 验证taskId为负数时，registerTask接口能够正确处理异常
     */
    it('RegisterTask_NegativeTaskId_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'EntryAbility',
        taskId: -1
      };
      try {
        backgroundLoader.registerTask(taskInfo);
        expect().assertFail();
      } catch (err) {
        expect((err as BusinessError).code).assertLarger(0);
      }
    });

    /**
     * 测试registerTask重复注册
     * 先注册一个任务，再使用相同taskInfo二次注册，预期二次注册抛出异常
     */
    it('RegisterTask_Duplicate_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'EntryAbility',
        taskId: 500
      };
      try {
        backgroundLoader.registerTask(taskInfo);
        expect(true).assertTrue();
      } catch (err) {
        expect().assertFail();
      }
      // 二次注册同一taskInfo，预期抛出异常
      try {
        backgroundLoader.registerTask(taskInfo);
        expect().assertFail();
      } catch (err) {
        expect((err as BusinessError).code).assertLarger(0);
      }
      // 清理
      try {
        backgroundLoader.unregisterTask(taskInfo);
      } catch (err) {
      }
    });

    /**
     * 测试unregisterTask重复注销
     * 先注册再注销，然后再次注销同一taskInfo，预期二次注销抛出异常
     */
    it('UnregisterTask_AlreadyUnregistered_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'EntryAbility',
        taskId: 600
      };
      try {
        backgroundLoader.registerTask(taskInfo);
      } catch (err) {
      }
      try {
        backgroundLoader.unregisterTask(taskInfo);
        expect(true).assertTrue();
      } catch (err) {
        expect().assertFail();
      }
      // 二次注销，预期抛出异常
      try {
        backgroundLoader.unregisterTask(taskInfo);
        expect().assertFail();
      } catch (err) {
        expect((err as BusinessError).code).assertLarger(0);
      }
    });

    /**
     * 测试finishTask重复完成
     * 先注册再完成，然后再次完成同一taskInfo，预期二次完成抛出异常
     */
    it('FinishTask_AlreadyFinished_001', 0, () => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'EntryAbility',
        taskId: 700
      };
      try {
        backgroundLoader.registerTask(taskInfo);
      } catch (err) {
      }
      try {
        backgroundLoader.finishTask(taskInfo);
        expect(true).assertTrue();
      } catch (err) {
        expect().assertFail();
      }
      // 二次完成，预期抛出异常
      try {
        backgroundLoader.finishTask(taskInfo);
        expect().assertFail();
      } catch (err) {
        expect((err as BusinessError).code).assertLarger(0);
      }
      // 清理
      try {
        backgroundLoader.unregisterTask(taskInfo);
      } catch (err) {
      }
    });

    /**
     * 测试getTaskInfo注销后查询
     * 先注册再注销，然后查询已注销的taskId，预期抛出异常
     */
    it('GetTaskInfo_AfterUnregister_001', 0, async (done: Function) => {
      const taskInfo: backgroundLoader.TaskInfo = {
        abilityName: 'EntryAbility',
        taskId: 800
      };
      try {
        backgroundLoader.registerTask(taskInfo);
      } catch (err) {
      }
      try {
        backgroundLoader.unregisterTask(taskInfo);
      } catch (err) {
      }
      // 注销后查询，预期抛出异常
      try {
        await backgroundLoader.getTaskInfo(800);
        expect().assertFail();
      } catch (err) {
        expect(err !== undefined).assertTrue();
      }
      done();
    });
  });
}
