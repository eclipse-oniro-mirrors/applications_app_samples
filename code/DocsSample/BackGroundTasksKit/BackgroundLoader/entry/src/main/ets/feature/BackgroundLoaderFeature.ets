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

import { backgroundLoader } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import Logger from '../util/Logger';
import { MyMessageAble } from '../model/MyMessageAble';
import { rpc } from '@kit.IPCKit';

const TAG: string = 'BackgroundLoaderFeature';

/**
 * funCallBack 后台加载任务启动回调
 * 当backgroundLoader触发ON_START事件时调用，执行后台加载任务逻辑：
 * 1. 从AppStorage读取UI层存储的taskAbilityName和taskId，构造taskInfo
 * 2. 调用backgroundLoader.finishTask完成任务
 * 3. 若finishTask失败，执行异常降级：unregisterTask注销任务
 *
 * @param pdata 从调用方传递的MessageSequence数据
 * @returns 返回MyMessageAble对象，包含任务运行状态信息
 */
export function funCallBack(pdata: rpc.MessageSequence): rpc.Parcelable {
  Logger.info(TAG, 'Task started [backgroundLoader.ON_START callback]');
  const onStartCount: number = AppStorage.get<number>('onStartCount') ?? 0;
  AppStorage.setOrCreate('onStartCount', onStartCount + 1);
  const skipFinish: boolean = AppStorage.get<boolean>('skipFinish') ?? false;
  if (skipFinish) {
    Logger.info(TAG, 'skip finishTask due to skipFinish switch is on');
    return new MyMessageAble();
  }
  const abilityName: string = AppStorage.get<string>('taskAbilityName') ?? '';
  const taskId: number = AppStorage.get<number>('taskId') ?? 0;
  const taskInfo: backgroundLoader.TaskInfo = {
    abilityName: abilityName,
    taskId: taskId
  };
  try {
    backgroundLoader.finishTask(taskInfo);
    Logger.info(TAG, 'finishTask successes in funCallBack');
  } catch (err) {
    Logger.error(TAG, `finishTask failed in funCallBack: ${JSON.stringify(err)}`);
    // 异常降级：注销任务
    try {
      backgroundLoader.unregisterTask(taskInfo);
      Logger.info(TAG, 'degradation unregisterTask successes');
    } catch (degradeErr) {
      Logger.error(TAG, `degradation unregisterTask failed: ${JSON.stringify(degradeErr)}`);
    }
  }
  return new MyMessageAble();
}

/**
 * onStopCallBack 后台加载任务停止回调
 * 当backgroundLoader触发ON_STOP事件时调用，处理任务停止逻辑
 * 读取MessageSequence中的taskId、abilityName、stopCode和message信息
 *
 * @param pdata 从调用方传递的MessageSequence数据，包含taskId、abilityName、stopCode、message
 * @returns 返回MyMessageAble对象，包含停止原因信息
 */
export function onStopCallBack(pdata: rpc.MessageSequence): rpc.Parcelable {
  Logger.info(TAG, 'Task stopped');
  const onStopCount: number = AppStorage.get<number>('onStopCount') ?? 0;
  AppStorage.setOrCreate('onStopCount', onStopCount + 1);
  const taskId: number = pdata.readInt();
  const abilityName: string = pdata.readString();
  const stopCode: number = pdata.readInt();
  const message: string = pdata.readString();
  Logger.info(TAG, `onStopCallBack: taskId=${taskId}, abilityName=${abilityName}, ` +
    `stopCode=${stopCode}, message=${message}`);
  return new MyMessageAble();
}

/**
 * BackgroundLoaderModel 业务逻辑封装类
 * 封装了backgroundLoader模块的核心API调用，供UI界面调用
 */
export class BackgroundLoaderModel {
  /**
   * registerTask 注册后台加载任务
   * 调用backgroundLoader.registerTask接口注册指定abilityName和taskId的后台加载任务
   *
   * @param abilityName 目标Ability名称
   * @param taskId 任务ID
   * @returns Promise<string> 返回"Success"表示注册成功，返回错误信息表示注册失败
   */
  async registerTask(abilityName: string, taskId: number): Promise<string> {
    Logger.info(TAG, `registerTask: abilityName=${abilityName}, taskId=${taskId}`);
    // [Start backgroundLoader_registerTask]
    const taskInfo: backgroundLoader.TaskInfo = {
      abilityName: abilityName,
      taskId: taskId
    };
    try {
      backgroundLoader.registerTask(taskInfo);
      Logger.info(TAG, 'registerTask successes');
      return 'Success';
    } catch (err) {
      const errMsg = JSON.stringify(err);
      Logger.error(TAG, `registerTask failed: ${errMsg}`);
      return `Failed: ${(err as BusinessError).message ?? errMsg}`;
    }
    // [End backgroundLoader_registerTask]
  }

  /**
   * unregisterTask 注销后台加载任务
   * 调用backgroundLoader.unregisterTask接口注销指定abilityName和taskId的后台加载任务
   *
   * @param abilityName 目标Ability名称
   * @param taskId 任务ID
   * @returns Promise<string> 返回"Success"表示注销成功，返回错误信息表示注销失败
   */
  async unregisterTask(abilityName: string, taskId: number): Promise<string> {
    Logger.info(TAG, `unregisterTask: abilityName=${abilityName}, taskId=${taskId}`);
    // [Start backgroundLoader_unregisterTask]
    const taskInfo: backgroundLoader.TaskInfo = {
      abilityName: abilityName,
      taskId: taskId
    };
    try {
      backgroundLoader.unregisterTask(taskInfo);
      Logger.info(TAG, 'unregisterTask successes');
      return 'Success';
    } catch (err) {
      const errMsg = JSON.stringify(err);
      Logger.error(TAG, `unregisterTask failed: ${errMsg}`);
      return `Failed: ${(err as BusinessError).message ?? errMsg}`;
    }
    // [End backgroundLoader_unregisterTask]
  }

  /**
   * finishTask 完成后台加载任务
   * 调用backgroundLoader.finishTask接口完成指定abilityName和taskId的后台加载任务
   *
   * @param abilityName 目标Ability名称
   * @param taskId 任务ID
   * @returns Promise<string> 返回"Success"表示完成成功，返回错误信息表示完成失败
   */
  async finishTask(abilityName: string, taskId: number): Promise<string> {
    Logger.info(TAG, `finishTask: abilityName=${abilityName}, taskId=${taskId}`);
    // [Start backgroundLoader_finishTask]
    const taskInfo: backgroundLoader.TaskInfo = {
      abilityName: abilityName,
      taskId: taskId
    };
    try {
      backgroundLoader.finishTask(taskInfo);
      Logger.info(TAG, 'finishTask successes');
      return 'Success';
    } catch (err) {
      const errMsg = JSON.stringify(err);
      Logger.error(TAG, `finishTask failed: ${errMsg}`);
      return `Failed: ${(err as BusinessError).message ?? errMsg}`;
    }
    // [End backgroundLoader_finishTask]
  }

  /**
   * getTaskInfo 查询后台加载任务信息
   * 调用backgroundLoader.getTaskInfo接口查询指定taskId的后台加载任务信息
   *
   * @param taskId 任务ID
   * @returns Promise<string> 返回任务信息字符串（taskId和abilityName），失败时返回错误信息
   */
  async getTaskInfo(taskId: number): Promise<string> {
    Logger.info(TAG, `getTaskInfo: taskId=${taskId}`);
    // [Start backgroundLoader_getTaskInfo]
    try {
      const taskInfoData = await backgroundLoader.getTaskInfo(taskId);
      const result = `taskId=${taskInfoData.taskId}, abilityName=${taskInfoData.abilityName}`;
      Logger.info(TAG, `getTaskInfo result: ${result}`);
      return result;
    } catch (err) {
      const errMsg = JSON.stringify(err);
      Logger.error(TAG, `getTaskInfo failed: ${errMsg}`);
      return `Failed: ${(err as BusinessError).message ?? errMsg}`;
    }
    // [End backgroundLoader_getTaskInfo]
  }
}

export const backgroundLoaderModel: BackgroundLoaderModel = new BackgroundLoaderModel();
